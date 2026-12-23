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

// MenuBarExtra supplies its own backdrop. A borderless window lets the glass draw the only surface.
final class DashboardPanel: NSPanel {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var outsideClick: Any?
    override var canBecomeKey: Bool { true }

    init(tracker: MouseTracker) {
        let host = NSHostingView(rootView: Dashboard(tracker: tracker))
        let bounds = NSRect(origin: .zero, size: host.fittingSize)
        super.init(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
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
            let cornerRadius: CGFloat = 26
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
            backdrop.layer?.cornerRadius = 20
            backdrop.layer?.masksToBounds = true
            backdrop.addSubview(host)
            contentView = backdrop
        }
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        updateIcon(tracker.state)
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
        if event.type == .leftMouseDown, let anchor = statusButtonFrame,
           anchor.contains(event.cgEvent?.unflippedLocation ?? NSEvent.mouseLocation) {
            return
        }
        dismiss()
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    private func dismiss() {
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        outsideClick = nil
        orderOut(nil)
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

private struct Dashboard: View {
    @ObservedObject var tracker: MouseTracker
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showInfo = false
    @State private var period = Period.day
    @State private var historyDate: Date?

    private var status: String {
        switch tracker.state {
        case .recording: return Localization.text("Recording")
        case .paused: return Localization.text("Paused")
        case .unavailable: return Localization.text("Cannot monitor the mouse")
        }
    }

    var body: some View {
        let stats = tracker.snapshot
        let total = Reading(stats.total, fractionDigits: 2)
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
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
                        period = option
                        historyDate = nil
                    }
                }
                moreMenu
            }
            .padding(.horizontal, 6)

            ZStack {
                MileageGauge(progress: progress, period: period)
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
                    metric(Localization.text("Total distance"), value: total.value, unit: total.unit)
                    metric(Localization.text("Left clicks"), value: counts.leftClicks.formatted())
                        .help(Localization.text("Total left clicks: \(stats.leftClicks.formatted())"))
                    metric(Localization.text("Right clicks"), value: counts.rightClicks.formatted())
                        .help(Localization.text("Total right clicks: \(stats.rightClicks.formatted())"))
                }
            }
        }
        .monospacedDigit()
        .padding(16)
        .frame(width: 320)
        .onAppear { tracker.refreshDay() }
    }

    @ViewBuilder private var moreMenu: some View {
        let menu = Menu {
            Button(action: tracker.toggle) {
                switch tracker.state {
                case .recording: Label(Localization.text("Pause recording"), systemImage: "pause.fill")
                case .paused: Label(Localization.text("Resume recording"), systemImage: "play.fill")
                case .unavailable: Label(Localization.text("Try again"), systemImage: "arrow.clockwise")
                }
            }
            Button { showInfo = true } label: {
                Label(Localization.text("About these statistics"), systemImage: "info.circle")
            }
            Divider()
            Button(Localization.text("Quit Odomouse")) { NSApp.terminate(nil) }.keyboardShortcut("q")
            if let version = OdomouseApp.version {
                Divider()
                Text(Localization.text("Version \(version)"))
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(width: PeriodSelector.height, height: PeriodSelector.height)
        .contentShape(Circle())
        .accessibilityLabel(Localization.text("More actions"))
        .help(Localization.text("\(status) · More actions"))
        .popover(isPresented: $showInfo) {
            let stats = tracker.snapshot
            VStack(alignment: .leading, spacing: 12) {
                Text(Localization.text("All-time statistics")).font(.headline)
                Text(Localization.text("Left clicks: \(stats.leftClicks.formatted()) · Right clicks: \(stats.rightClicks.formatted())"))
                Divider()
                Text(Localization.text("In the daily view, the arc fills at the average distance of up to seven preceding days. For weeks, months, and years, green shows the selected period’s share of total distance."))
                Text(Localization.text("Weeks start on Monday. Click a past date to return to the current period."))
                Text(Localization.text("Daily click counts are available from when period tracking was added. Older clicks appear in the all-time totals."))
                Text(Localization.text("Distance is estimated from the cursor path and screen dimensions, including trackpad movement and dragging. Only totals are stored on this Mac."))
            }
            .lineSpacing(3).frame(width: 240, alignment: .leading).padding()
        }

        if #available(macOS 26.0, *) {
            menu.glassEffect(.regular.interactive(), in: Circle())
        } else {
            menu.background(.regularMaterial, in: Circle())
        }
    }

    private func animatedNumber(_ value: String) -> some View {
        Text(value)
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: value)
    }

    private func metric(_ title: String, value: String, unit: String? = nil) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                animatedNumber(value)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                if let unit { Text(unit).font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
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
