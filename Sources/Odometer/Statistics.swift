import Foundation

public enum Period: String, CaseIterable {
    case day, week, month, year

    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    private var component: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        case .year: return .year
        }
    }

    public func interval(containing date: Date) -> DateInterval {
        Self.calendar.dateInterval(of: component, for: date)!
    }

    public func previous(before interval: DateInterval) -> Date {
        Self.calendar.date(byAdding: component, value: -1, to: interval.start)!
    }
}

public struct Counts: Codable, Equatable {
    public fileprivate(set) var metres = 0.0
    public fileprivate(set) var leftClicks = 0
    public fileprivate(set) var rightClicks = 0

    fileprivate mutating func include(_ other: Counts) {
        metres += other.metres
        leftClicks += other.leftClicks
        rightClicks += other.rightClicks
    }
}

public struct Statistics: Codable, Equatable {
    public private(set) var total = 0.0
    public private(set) var leftClicks = 0
    public private(set) var rightClicks = 0
    public private(set) var day: DateInterval
    // Keep today's hot counters separate so publishing a snapshot never copies the history on each move.
    private var current = Counts()
    private var history: [Date: Counts] = [:]

    public init(now: Date = .now) {
        day = Period.day.interval(containing: now)
    }

    public var firstDay: Date { min(history.keys.min() ?? day.start, day.start) }
    public var today: Double { current.metres }

    public func counts(in interval: DateInterval) -> Counts {
        if interval == day { return current }
        let dates = interval.start..<interval.end
        var result = dates.contains(day.start) ? current : Counts()
        for (date, counts) in history where dates.contains(date) {
            result.include(counts)
        }
        return result
    }

    public func share(of counts: Counts) -> Double {
        total > 0 ? min(counts.metres / total, 1) : 0
    }

    public func dailyAverage(before date: Date) -> Double? {
        let calendar = Period.calendar
        let end = calendar.startOfDay(for: date)
        guard let weekStart = calendar.date(byAdding: .day, value: -7, to: end) else { return nil }
        let start = max(weekStart, calendar.startOfDay(for: firstDay))
        guard let days = calendar.dateComponents([.day], from: start, to: end).day, days > 0 else { return nil }

        let metres = counts(in: DateInterval(start: start, end: end)).metres
        return metres > 0 ? metres / Double(days) : nil
    }

    public mutating func rollDay(at time: Date) {
        let next = Period.day.interval(containing: time)
        guard day != next else { return }
        if current != Counts() { history[day.start] = current }
        day = next
        current = history.removeValue(forKey: next.start) ?? Counts()
    }

    public mutating func add(metres: Double, at time: Date = .now) {
        if time >= day.end || time < day.start { rollDay(at: time) }
        current.metres += metres
        total += metres
    }

    public enum Button { case left, right }

    public mutating func click(_ button: Button, at time: Date = .now) {
        if time >= day.end || time < day.start { rollDay(at: time) }
        switch button {
        case .left:
            current.leftClicks += 1
            leftClicks += 1
        case .right:
            current.rightClicks += 1
            rightClicks += 1
        }
    }

    private static let key = "statistics.v2"

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    private struct Legacy: Decodable {
        let today, total: Double
        let leftClicks, rightClicks: Int
        let day: DateInterval
    }

    public static func load(from defaults: UserDefaults = .standard, now: Date = .now) -> Statistics {
        if let data = defaults.data(forKey: key),
           var stats = try? JSONDecoder().decode(Statistics.self, from: data) {
            stats.rollDay(at: now)
            return stats
        }
        guard let data = defaults.data(forKey: "statistics.v1"),
              let old = try? JSONDecoder().decode(Legacy.self, from: data)
        else { return Statistics(now: now) }
        var stats = Statistics(now: old.day.start)
        stats.current.metres = old.today
        stats.total = old.total
        // Version 1 did not record dates for clicks, so they only belong to the lifetime totals.
        stats.leftClicks = old.leftClicks
        stats.rightClicks = old.rightClicks
        stats.rollDay(at: now)
        stats.save(to: defaults)
        return stats
    }
}
