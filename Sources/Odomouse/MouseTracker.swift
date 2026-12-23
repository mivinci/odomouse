import AppKit
import Odometer

@MainActor
final class MouseTracker: NSObject, NSApplicationDelegate, ObservableObject {
    enum State { case recording, paused, unavailable }

    private var panel: DashboardPanel?
    @Published private(set) var state = State.paused {
        didSet { panel?.updateIcon(state) }
    }
    @Published private(set) var snapshot = Statistics.load()
    private lazy var stats = snapshot
    private var path = CursorPath(displays: [])
    private var monitors: [Any] = []
    private var refreshPending = false
    private var savePending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(refreshDisplays), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(self, selector: #selector(refreshDay), name: .NSCalendarDayChanged, object: nil)
        center.addObserver(self, selector: #selector(refreshDay), name: .NSSystemTimeZoneDidChange, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(save), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(refreshDisplays), name: NSWorkspace.didWakeNotification, object: nil)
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
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged,
                                           .otherMouseDragged, .leftMouseDown, .rightMouseDown]
        guard let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in
            self?.record($0)
        }) else {
            state = .unavailable
            return
        }
        monitors.append(global)
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.record(event)
            return event
        }) {
            monitors.append(local)
        }
        state = .recording
    }

    private func stop() {
        state = .paused
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        path.reset()
        snapshot = stats
        save()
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

    private func record(_ event: NSEvent) {
        guard state == .recording else { return }
        switch event.type {
        case .leftMouseDown: stats.click(.left)
        case .rightMouseDown: stats.click(.right)
        default:
            guard let point = event.cgEvent?.location else { return }
            let distance = path.move(to: point)
            guard distance > 0 else { return }
            stats.add(metres: distance)
        }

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
