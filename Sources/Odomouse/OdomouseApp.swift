import ServiceManagement
import SwiftUI
import Odometer

@main
struct OdomouseApp {
    static let version: String? = {
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            return version
        }
        guard let resource = Bundle.module.url(forResource: "Version", withExtension: "txt"),
              let version = try? String(contentsOf: resource, encoding: .utf8)
        else { return nil }
        return version.trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let tracker = MouseTracker()
        app.setActivationPolicy(.accessory)
        app.delegate = tracker
        withExtendedLifetime(tracker) { app.run() }
    }
}

private let blue = Color(red: 0.15, green: 0.56, blue: 0.97)
private let green = Color(red: 0.12, green: 0.76, blue: 0.47)

private var panelCornerRadius: CGFloat {
    if #available(macOS 26.0, *) { return 26 }
    return 20
}

// A borderless window lets the glass draw the only surface.
private extension NSPanel {
    func installSurface(_ host: NSView) {
        let bounds = NSRect(origin: .zero, size: host.fittingSize)
        let cornerRadius = min(panelCornerRadius, bounds.height / 2)
        setContentSize(bounds.size)
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            hasShadow = false
            let glass = NSGlassEffectView(frame: bounds)
            glass.style = .regular
            glass.cornerRadius = cornerRadius
            glass.contentView = host
            glass.autoresizingMask = [.width, .height]

            // The active glass shadow extends past its own rounded outline.
            let container = NSView(frame: bounds)
            container.wantsLayer = true
            container.layer?.cornerCurve = .continuous
            container.layer?.cornerRadius = cornerRadius
            container.layer?.masksToBounds = true
            container.addSubview(glass)
            contentView = container
        } else {
            hasShadow = true
            let backdrop = NSVisualEffectView(frame: bounds)
            backdrop.material = .popover
            backdrop.blendingMode = .behindWindow
            backdrop.state = .active
            backdrop.wantsLayer = true
            backdrop.layer?.cornerRadius = cornerRadius
            backdrop.layer?.masksToBounds = true
            backdrop.addSubview(host)
            contentView = backdrop
        }
    }
}

final class DashboardPanel: NSPanel {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var outsideClick: Any?
    private var comparison: (panel: NSPanel, host: NSHostingView<ComparisonCard>)?
    override var canBecomeKey: Bool { true }

    init(tracker: MouseTracker) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        let dashboard = Dashboard(tracker: tracker) { [weak self] card in
            self?.presentComparison(card)
        }
        installSurface(NSHostingView(rootView: dashboard))
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        updateIcon(tracker.state)
    }

    private func presentComparison(_ card: ComparisonCard?) {
        guard let card, isVisible else {
            if let comparison {
                removeChildWindow(comparison.panel)
                comparison.panel.orderOut(nil)
                self.comparison = nil
            }
            return
        }
        if let comparison {
            comparison.host.rootView = card
            if comparison.panel.frame.width != card.width {
                comparison.panel.setContentSize(comparison.host.fittingSize)
            }
            return
        }

        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        let host = NSHostingView(rootView: card)
        panel.installSurface(host)
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        let gap: CGFloat = 6
        var origin = NSPoint(x: frame.minX, y: frame.minY - gap - panel.frame.height)
        if let visible = screen?.visibleFrame, origin.y < visible.minY {
            // On a short display, keep the card beside the dashboard instead of covering it.
            let left = frame.minX - gap - panel.frame.width
            origin = NSPoint(x: left >= visible.minX ? left : frame.maxX + gap, y: frame.minY)
        }
        panel.setFrameOrigin(origin)
        comparison = (panel, host)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.14
            panel.contentView?.layer?.add(fade, forKey: "appear")
        }
        addChildWindow(panel, ordered: .above)
    }

    func updateIcon(_ state: MouseTracker.State) {
        guard let button = item.button else { return }
        button.alphaValue = state == .paused ? 0.45 : 1
        switch state {
        case .recording, .paused:
            button.image = Logo.menuImage
            button.setAccessibilityLabel(Localization.text(state == .paused ? "Odomouse paused" : "Odomouse mouse distance"))
        case .unavailable:
            button.image = NSImage(systemSymbolName: "exclamationmark.circle",
                                   accessibilityDescription: Localization.text("Cannot monitor the mouse"))
            button.setAccessibilityLabel(Localization.text("Odomouse cannot monitor the mouse"))
        }
    }

    private var statusButtonFrame: NSRect? {
        guard let button = item.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    func isStatusButtonEvent(_ event: NSEvent) -> Bool {
        if let window = item.button?.window, event.window === window { return true }
        guard let anchor = statusButtonFrame else { return false }
        return anchor.contains(event.cgEvent?.unflippedLocation ?? NSEvent.mouseLocation)
    }

    @objc private func togglePanel() {
        if isVisible { dismiss(); return }
        guard let anchor = statusButtonFrame, let screen = item.button?.window?.screen else { return }
        let visible = screen.visibleFrame.insetBy(dx: 6, dy: 0)
        let x = min(max(anchor.midX - frame.width / 2, visible.minX), visible.maxX - frame.width)
        setFrameTopLeftPoint(NSPoint(x: x.rounded(), y: min(anchor.minY, visible.maxY) - 5))
        makeKeyAndOrderFront(nil)
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            self?.handleOutsideClick(event)
        }
    }

    private func handleOutsideClick(_ event: NSEvent) {
        // The status button's action toggles the panel after mouse-down.
        if event.type == .leftMouseDown, isStatusButtonEvent(event) { return }
        dismiss()
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    private func dismiss() {
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        outsideClick = nil
        presentComparison(nil)
        orderOut(nil)
    }
}

private struct ComparisonCard: View, Equatable {
    let comparison: DistanceComparison
    let summary: String
    let width: CGFloat

    init(metres: Double, index: Int) {
        let options = DistanceComparison.options(for: metres)
        let choice = options[index % options.count]
        comparison = choice
        summary = choice.summary(for: metres)
        // Leave space for both place names throughout the cycle, including sports.
        if case .walk = options[0] {
            width = 240
        } else {
            width = 210
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: comparison.symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 21)
            Text(summary)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .frame(width: width, height: 40, alignment: .leading)
        .accessibilityHidden(true)
    }
}

private struct Reading {
    let value: String
    let unit: String

    init(_ metres: Double, fractionDigits: Int? = nil) {
        let km = metres >= 1000
        let digits = fractionDigits ?? (km ? 3 : metres < 10 ? 2 : 1)
        value = (km ? metres / 1000 : metres).formatted(.number.precision(.fractionLength(digits)))
        unit = Localization.text(km ? "km" : "m")
    }
}

private extension Period {
    var label: String {
        switch self {
        case .day: return Localization.text("Day")
        case .week: return Localization.text("Week")
        case .month: return Localization.text("Month")
        case .year: return Localization.text("Year")
        }
    }

    var currentTitle: String {
        switch self {
        case .day: return Localization.text("Today")
        case .week: return Localization.text("This week")
        case .month: return Localization.text("This month")
        case .year: return Localization.text("This year")
        }
    }

    func historicalTitle(for interval: DateInterval, relativeTo today: Date) -> String {
        let calendar = Period.calendar
        let locale = Localization.dateLocale
        let start = interval.start
        let sameYear = calendar.isDate(start, equalTo: today, toGranularity: .year)
        let date = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch self {
        case .day:
            let day = date.month(.abbreviated).day()
            return start.formatted(sameYear ? day : day.year())
        case .week:
            let last = calendar.date(byAdding: .day, value: -1, to: interval.end)!
            let week = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .month(.abbreviated).day()
            return (start..<last).formatted(sameYear ? week : week.year())
        case .month:
            let month = date.month(.abbreviated)
            return start.formatted(sameYear ? month : month.year())
        case .year:
            return start.formatted(date.year())
        }
    }
}

private struct PeriodSelector: View {
    static let height: CGFloat = 28

    let selection: Period
    let select: (Period) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragX: CGFloat?

    var body: some View {
        GeometryReader { proxy in
            let options = Period.allCases
            let step = max(proxy.size.width / CGFloat(options.count), 1)
            let index = options.firstIndex(of: selection) ?? 0
            let last = CGFloat(options.count - 1)
            let position = dragX.map { min(max($0 / step - 0.5, 0), last) } ?? CGFloat(index)
            let target = Int(position.rounded())

            ZStack(alignment: .leading) {
                // Keep a single glass surface alive, including during rapid changes of direction.
                thumb
                    .frame(width: step, height: proxy.size.height)
                    .scaleEffect(x: dragX != nil && !reduceMotion ? 1.06 : 1)
                    .offset(x: position * step)
                    .animation(reduceMotion ? nil : .interactiveSpring(response: dragX == nil ? 0.30 : 0.12,
                                                                      dampingFraction: 0.84), value: position)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: dragX != nil)
                    .allowsHitTesting(false)

                HStack(spacing: 0) {
                    ForEach(options, id: \.self) { option in
                        Button { select(option) } label: {
                            Text(option.label)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.primary.opacity(option == options[target] ? 1 : 0.66))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option == selection ? .isSelected : [])
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: target)
                .highPriorityGesture(DragGesture(minimumDistance: 3)
                    .updating($dragX) { value, x, _ in x = value.location.x }
                    .onEnded { value in
                        let slot = min(max(Int(value.location.x / step), 0), options.count - 1)
                        select(options[slot])
                    })
                .onMoveCommand { direction in
                    if direction == .left, index > 0 { select(options[index - 1]) }
                    if direction == .right, index < options.count - 1 { select(options[index + 1]) }
                }
            }
        }
        .padding(.horizontal, 3)
        .frame(height: Self.height)
        .background(.primary.opacity(0.075), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Localization.text("Statistics period"))
    }

    @ViewBuilder private var thumb: some View {
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            Capsule().fill(.regularMaterial).shadow(color: .black.opacity(0.12), radius: 2, y: 1)
        }
    }
}

private struct DashboardActionRow: View {
    private static let menuFont = Font(NSFont.menuFont(ofSize: 0) as CTFont)

    let title: String
    var symbol: String? = nil
    var detail: String? = nil
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let selectionText = Color(nsColor: .selectedMenuItemTextColor)
        let titleColor = isHovered ? selectionText : Color.primary
        let detailColor = isHovered ? selectionText : Color.secondary

        Button(action: action) {
            HStack(spacing: 8) {
                Group {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(detailColor)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 18, height: 16)
                .accessibilityHidden(true)
                Text(title)
                    .font(Self.menuFont)
                    .foregroundStyle(titleColor)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 8)
                if let detail {
                    Text(detail).font(Self.menuFont).foregroundStyle(detailColor)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .contentShape(.rect(cornerRadius: 7))
            .background(isHovered ? Color(nsColor: .controlAccentColor) : .clear,
                        in: .rect(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct Dashboard: View {
    @ObservedObject var tracker: MouseTracker
    let presentComparison: (ComparisonCard?) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showMore = false
    @State private var showInfo = false
    @State private var loginItemStatus: SMAppService.Status = .notRegistered
    @State private var loginItemError: String?
    @State private var showLoginItemError = false
    @State private var period = Period.day
    @State private var historyDate: Date?
    @State private var comparisonIndex: Int?
    @State private var lastComparison: DistanceComparison?

    private var periodAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.24)
    }

    private var status: String {
        switch tracker.state {
        case .recording: return Localization.text("Recording")
        case .paused: return Localization.text("Paused")
        case .unavailable: return Localization.text("Cannot monitor the mouse")
        }
    }

    var body: some View {
        let stats = tracker.snapshot
        let total = Reading(stats.total, fractionDigits: 3)
        let card = comparisonIndex.map { ComparisonCard(metres: stats.total, index: $0) }
        let current = period.interval(containing: stats.day.start)
        let interval = historyDate.map { period.interval(containing: $0) } ?? current
        let counts = stats.counts(in: interval)
        let dailyAverage = period == .day ? stats.dailyAverage(before: interval.start) : nil
        let progress: Double? = period == .day ? dailyAverage.map { counts.metres / $0 } : stats.share(of: counts)
        let isCurrent = interval == current
        let title = isCurrent ? period.currentTitle : period.historicalTitle(for: interval, relativeTo: stats.day.start)

        VStack(spacing: 16) {
            HStack(spacing: 10) {
                PeriodSelector(selection: period) { option in
                    guard option != period else { return }
                    withAnimation(periodAnimation) {
                        period = option
                        historyDate = nil
                    }
                }
                moreMenu
            }
            .padding(.horizontal, 6)

            ZStack {
                MileageGauge(progress: progress, period: period)
                    .animation(periodAnimation, value: historyDate)
                VStack(spacing: 4) {
                    HStack(spacing: 5) {
                        Circle().fill(tracker.state == .recording ? green : Color.orange)
                            .frame(width: 7, height: 7)
                            .help(status).accessibilityLabel(status)
                        if isCurrent {
                            Text(title).foregroundStyle(.secondary)
                        } else {
                            Button(title) { historyDate = nil }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                                .help(Localization.text("Back to current period"))
                        }
                    }
                    .font(.callout.weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(width: 156)
                    let reading = Reading(counts.metres)
                    animatedNumber(reading.value)
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1).minimumScaleFactor(0.45).frame(width: 146)
                    Text(Localization.text("Distance (\(reading.unit))")).font(.callout).foregroundStyle(.secondary)
                }
                .offset(y: 15)

                HStack {
                    if interval.start > stats.firstDay {
                        Button {
                            historyDate = period.previous(before: interval)
                        } label: {
                            Image(systemName: "chevron.left").frame(width: 28, height: 40).contentShape(Rectangle())
                        }
                        .accessibilityLabel(Localization.text("Previous period"))
                    }
                    Spacer()
                    if !isCurrent {
                        Button {
                            historyDate = interval.end < current.start ? interval.end : nil
                        } label: {
                            Image(systemName: "chevron.right").frame(width: 28, height: 40).contentShape(Rectangle())
                        }
                        .accessibilityLabel(Localization.text("Next period"))
                    }
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .font(.system(size: 14, weight: .semibold))
                .offset(y: 15)
            }
            .frame(height: 186)
            .overlay(alignment: .bottom) {
                if period == .day {
                    let reference = dailyAverage.map { value in
                        let average = Reading(value)
                        return Localization.text("Daily avg. \(average.value) \(average.unit)")
                    }
                    Text(reference ?? Localization.text("No daily average yet"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: 116)
                        .padding(.bottom, 1)
                }
            }

            VStack(spacing: 12) {
                Divider()
                HStack(spacing: 8) {
                    Button(action: advanceComparison) {
                        metric(Localization.text("Total distance (\(total.unit))"), value: total.value)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Localization.text("Total distance"))
                    .accessibilityValue([total.value, total.unit, card?.summary]
                        .compactMap { $0 }.joined(separator: " "))
                    .accessibilityHint(Localization.text("Click to change the comparison"))
                    .onHover(perform: updateComparisonHover)
                    .onChange(of: card) { card in
                        if let card { lastComparison = card.comparison }
                        presentComparison(card)
                    }
                    metric(Localization.text("Left clicks"), value: counts.leftClicks.formatted())
                        .help(Localization.text("Total left clicks: \(stats.leftClicks.formatted())"))
                    metric(Localization.text("Right clicks"), value: counts.rightClicks.formatted())
                        .help(Localization.text("Total right clicks: \(stats.rightClicks.formatted())"))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
                if notification.object is DashboardPanel { comparisonIndex = nil }
            }
        }
        .monospacedDigit()
        .padding(16)
        .frame(width: 320)
        .onAppear { tracker.refreshDay() }
        .alert(Localization.text("Could not change Launch at Login"), isPresented: $showLoginItemError,
               presenting: loginItemError) { _ in
            Button(Localization.text("OK"), role: .cancel) {}
        } message: { error in
            Text(error)
        }
    }

    private func advanceComparison() {
        comparisonIndex = DistanceComparison.nextIndex(for: tracker.snapshot.total, after: lastComparison)
    }

    private func updateComparisonHover(_ hovering: Bool) {
        if !hovering {
            comparisonIndex = nil
        } else if comparisonIndex == nil {
            advanceComparison()
        }
    }

    @ViewBuilder private var moreMenu: some View {
        let button = Button {
            if !showMore {
                loginItemStatus = SMAppService.mainApp.status
                showInfo = false
            }
            showMore.toggle()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(width: PeriodSelector.height, height: PeriodSelector.height)
        .contentShape(Circle())
        .accessibilityLabel(Localization.text("More actions"))
        .help(Localization.text("\(status) · More actions"))
        .popover(isPresented: $showMore, arrowEdge: .top) {
            if showInfo {
                statisticsInfo
            } else {
                moreActions
            }
        }

        if #available(macOS 26.0, *) {
            button.glassEffect(.regular.interactive(), in: Circle())
        } else {
            button.background(.regularMaterial, in: Circle())
        }
    }

    private var moreActions: some View {
        let recordingAction = switch tracker.state {
        case .recording: (Localization.text("Pause recording"), "pause.fill")
        case .paused: (Localization.text("Resume recording"), "play.fill")
        case .unavailable: (Localization.text("Try again"), "arrow.clockwise")
        }
        let loginItemDetail = switch loginItemStatus {
        case .enabled: Localization.text("On")
        case .requiresApproval: Localization.text("Needs Approval")
        default: Localization.text("Off")
        }

        return VStack(alignment: .leading, spacing: 0) {
            DashboardActionRow(title: recordingAction.0, symbol: recordingAction.1, action: tracker.toggle)
            DashboardActionRow(title: Localization.text("Launch at Login"), symbol: "power.circle", detail: loginItemDetail) {
                setLaunchAtLogin(loginItemStatus != .enabled)
            }
            DashboardActionRow(title: Localization.text("About these statistics"), symbol: "info.circle") {
                showInfo = true
            }
            Divider().padding(.horizontal, 8).padding(.vertical, 3)
            DashboardActionRow(title: Localization.text("Quit Odomouse"), detail: "⌘Q") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
            if let version = OdomouseApp.version {
                Text(Localization.text("Version \(version)"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 34)
                    .padding(.vertical, 4)
            }
        }
        .padding(8)
        .frame(minWidth: 208)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var statisticsInfo: some View {
        let stats = tracker.snapshot
        return VStack(alignment: .leading, spacing: 12) {
            DashboardActionRow(title: Localization.text("Back"), symbol: "chevron.left") {
                showInfo = false
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(Localization.text("All-time statistics")).font(.headline)
                Text(Localization.text("Left clicks: \(stats.leftClicks.formatted()) · Right clicks: \(stats.rightClicks.formatted())"))
                Divider()
                Text(Localization.text("In the daily view, the arc fills at the average distance of up to seven preceding days. For weeks, months, and years, green shows the selected period’s share of total distance."))
                Text(Localization.text("Weeks start on Monday. Click a past date to return to the current period."))
                Text(Localization.text("Daily click counts are available from when period tracking was added. Older clicks appear in the all-time totals."))
                Text(Localization.text("Distance is estimated from the cursor path and screen dimensions, including trackpad movement and dragging. Only totals are stored on this Mac."))
            }
            .lineSpacing(3)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
        }
        .padding(8)
        .frame(width: 268)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        let status = service.status
        let isRegistered = status == .enabled || status == .requiresApproval
        var registrationError: Error?
        do {
            if enabled && !isRegistered {
                try service.register()
            } else if !enabled && isRegistered {
                try service.unregister()
            }
        } catch {
            registrationError = error
        }

        loginItemStatus = service.status
        if enabled && loginItemStatus == .requiresApproval {
            showMore = false
            SMAppService.openSystemSettingsLoginItems()
        } else if let registrationError {
            showMore = false
            loginItemError = registrationError.localizedDescription
            showLoginItemError = true
        }
    }

    private func animatedNumber(_ value: String) -> some View {
        Text(value)
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: value)
    }

    private func metric(_ title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
                .minimumScaleFactor(0.85)
            animatedNumber(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.6)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
    }
}

private struct GaugeArc: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        var arc = Path()
        arc.addArc(center: CGPoint(x: rect.midX, y: rect.minY + 108), radius: 98,
                   startAngle: .degrees(135), endAngle: .degrees(135 + 270 * fraction), clockwise: false)
        return arc.strokedPath(StrokeStyle(lineWidth: 16, lineCap: .round))
    }
}

private struct MileageGauge: View {
    let progress: Double?
    let period: Period

    private var progressDescription: String {
        guard let progress else { return Localization.text("No daily average yet") }
        let percentage = progress.formatted(.percent.precision(.fractionLength(1)))
        if period == .day {
            return Localization.text("\(percentage) of the daily average")
        }
        return Localization.text("Selected period: \(percentage) of total distance")
    }

    var body: some View {
        let description = progressDescription
        ZStack {
            GaugeArc(fraction: 1).fill(progress == nil ? Color.secondary.opacity(0.18) : blue)
            GaugeArc(fraction: min(progress ?? 0, 1)).fill(green)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
        .help(description)
    }
}
