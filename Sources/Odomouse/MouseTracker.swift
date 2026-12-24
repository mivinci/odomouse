import AppKit
import Odometer

@MainActor
final class MouseTracker: NSObject, NSApplicationDelegate, ObservableObject {
    enum State { case recording, paused, unavailable }

    private struct MouseDown: Equatable {
        let type: NSEvent.EventType
        let number: Int
        let timestamp: TimeInterval
    }

    private var panel: DashboardPanel?
    @Published private(set) var state = State.paused {
        didSet { panel?.updateIcon(state) }
    }
    @Published private(set) var snapshot = Statistics.load()
    private lazy var stats = snapshot
    private var path = CursorPath(displays: [])
    private var monitors: [Any] = []
    private var clickTap: CFMachPort?
    private var recentMouseDowns: [MouseDown] = []
    private var refreshPending = false
    private var savePending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(refreshDisplays), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(self, selector: #selector(refreshDay), name: .NSCalendarDayChanged, object: nil)
        center.addObserver(self, selector: #selector(refreshDay), name: .NSSystemTimeZoneDidChange, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(save), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(refreshAfterWake), name: NSWorkspace.didWakeNotification, object: nil)
        start()
        panel = DashboardPanel(tracker: self)
    }

    func applicationWillTerminate(_ notification: Notification) {
        stop()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func toggle() {
        if state == .recording { stop() } else { start() }
    }

    private func start() {
        refreshDisplays()
        clickTap = makeClickTap()
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged,
                                           .otherMouseDragged, .leftMouseDown, .rightMouseDown]
        guard let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in
            self?.record($0)
        }) else {
            stopClickTap()
            state = .unavailable
            return
        }
        monitors.append(global)
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.record(event, fromLocalMonitor: true)
            return event
        }) {
            monitors.append(local)
        }
        state = .recording
    }

    private func stop() {
        state = .paused
        stopClickTap()
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        recentMouseDowns.removeAll()
        path.reset()
        snapshot = stats
        save()
    }

    private func makeClickTap() -> CFMachPort? {
        let mask: CGEventMask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
        let context = Unmanaged.passUnretained(self).toOpaque()
        // Observe presses before AppKit routes menu-bar events through its monitors.
        for location: CGEventTapLocation in [.cghidEventTap, .cgSessionEventTap] {
            guard let tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap,
                                              options: .listenOnly, eventsOfInterest: mask,
                                              callback: { _, type, event, context in
                if let context {
                    let tracker = Unmanaged<MouseTracker>.fromOpaque(context).takeUnretainedValue()
                    MainActor.assumeIsolated { tracker.recordClick(type) }
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: context) else { continue }

            guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
                CFMachPortInvalidate(tap)
                continue
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            return tap
        }
        return nil
    }

    private func stopClickTap() {
        if let clickTap { CFMachPortInvalidate(clickTap) }
        clickTap = nil
    }

    private var isClickTapActive: Bool {
        guard let clickTap else { return false }
        return CFMachPortIsValid(clickTap) && CGEvent.tapIsEnabled(tap: clickTap)
    }

    private func recordClick(_ type: CGEventType) {
        guard state == .recording, let clickTap else { return }
        switch type {
        case .leftMouseDown: stats.click(.left)
        case .rightMouseDown: stats.click(.right)
        case .tapDisabledByTimeout:
            if CFMachPortIsValid(clickTap) { CGEvent.tapEnable(tap: clickTap, enable: true) }
            return
        case .tapDisabledByUserInput:
            stopClickTap()
            return
        default:
            return
        }
        scheduleUpdate()
    }

    @objc private func refreshAfterWake() {
        refreshDisplays()
        guard state == .recording, !isClickTapActive else { return }
        stopClickTap()
        clickTap = makeClickTap()
    }

    @objc private func refreshDisplays() {
        // CGEvent.location and CGDisplayBounds both use Quartz global points, not backing pixels.
        path = CursorPath(displays: NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let id = number.uint32Value
            var size = CGDisplayScreenSize(id)
            if Int(CGDisplayRotation(id)) % 180 != 0 {
                size = CGSize(width: size.height, height: size.width)
            }
            return Display(bounds: CGDisplayBounds(id), millimetres: size)
        })
        refreshDay()
    }

    @objc func refreshDay() {
        stats.rollDay(at: .now)
        if snapshot != stats { snapshot = stats }
    }

    @objc private func save() {
        stats.save()
    }

    private func record(_ event: NSEvent, fromLocalMonitor: Bool = false) {
        guard state == .recording else { return }
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            // Keep counting if Quartz is disabled or its port is lost.
            guard !isClickTapActive else { return }
            // The menu bar delivers the physical press globally, then AppKit forwards a new local event.
            if fromLocalMonitor,
               event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == Int64(ProcessInfo.processInfo.processIdentifier),
               panel?.isStatusButtonEvent(event) == true {
                return
            }
            let mouseDown = MouseDown(type: event.type, number: event.eventNumber, timestamp: event.timestamp)
            guard !recentMouseDowns.contains(mouseDown) else { return }
            if recentMouseDowns.count == 32 { recentMouseDowns.removeFirst() }
            recentMouseDowns.append(mouseDown)
            stats.click(event.type == .leftMouseDown ? .left : .right)
        default:
            guard let point = event.cgEvent?.location else { return }
            let distance = path.move(to: point)
            guard distance > 0 else { return }
            stats.add(metres: distance)
        }
        scheduleUpdate()
    }

    private func scheduleUpdate() {
        // Keep every movement sample, but coalesce UI updates and disk writes independently.
        if !refreshPending {
            refreshPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self else { return }
                self.refreshPending = false
                self.snapshot = self.stats
            }
        }
        if !savePending {
            savePending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.savePending = false
                self?.save()
            }
        }
    }
}
