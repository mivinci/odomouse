import CoreGraphics
import XCTest
import Odometer

final class OdometerTests: XCTestCase {
    private let main = Display(bounds: CGRect(x: 0, y: 0, width: 1000, height: 500),
                               millimetres: CGSize(width: 500, height: 200))!

    func testUsesPhysicalSizePerAxisAndAccumulatesTurns() {
        var path = CursorPath(displays: [main])
        XCTAssertEqual(path.move(to: .zero), 0)
        XCTAssertEqual(path.move(to: CGPoint(x: 60, y: 100)), 0.05, accuracy: 1e-9)
        XCTAssertEqual(path.move(to: CGPoint(x: 60, y: 0)), 0.04, accuracy: 1e-9)
        XCTAssertEqual(path.move(to: .zero), 0.03, accuracy: 1e-9)
        XCTAssertEqual(path.move(to: .zero), 0)
    }

    func testResumeStartsANewPath() {
        var path = CursorPath(displays: [main])
        _ = path.move(to: .zero)
        path.reset()
        XCTAssertEqual(path.move(to: CGPoint(x: 700, y: 300)), 0)
        XCTAssertEqual(path.move(to: CGPoint(x: 600, y: 300)), 0.05, accuracy: 1e-9)
    }

    func testCrossingScreenBoundaryUsesBothScales() {
        let left = Display(bounds: CGRect(x: -1000, y: 0, width: 1000, height: 500),
                           millimetres: CGSize(width: 250, height: 125))!
        var path = CursorPath(displays: [left, main])
        _ = path.move(to: CGPoint(x: -100, y: 100))
        XCTAssertEqual(path.move(to: CGPoint(x: 100, y: 100)), 0.075, accuracy: 1e-9)
        XCTAssertEqual(path.move(to: CGPoint(x: 0, y: 100)), 0.05, accuracy: 1e-9)
        XCTAssertEqual(path.move(to: CGPoint(x: 0, y: 200)), 0.04, accuracy: 1e-9)
        XCTAssertEqual(path.move(to: CGPoint(x: -100, y: 200)), 0.025, accuracy: 1e-9)
    }

    func testGapDoesNotAddDistance() {
        let other = Display(bounds: CGRect(x: 1200, y: 0, width: 1000, height: 500),
                            millimetres: CGSize(width: 500, height: 200))!
        var path = CursorPath(displays: [main, other])
        _ = path.move(to: CGPoint(x: 900, y: 0))
        XCTAssertEqual(path.move(to: CGPoint(x: 1300, y: 0)), 0.1, accuracy: 1e-9)
    }

    func testMidnightKeepsLifetimeCounts() {
        let midnight = Calendar.current.startOfDay(for: .now)
        let before = midnight.addingTimeInterval(-1)
        var stats = Statistics(now: before)
        XCTAssertEqual(stats.share(of: stats.counts(in: stats.day)), 0)
        stats.add(metres: 6, at: before)
        stats.click(.left, at: before)
        stats.click(.left, at: before)
        stats.click(.right, at: before)
        stats.add(metres: 2, at: midnight)
        XCTAssertEqual(stats.today, 2)
        XCTAssertEqual(stats.total, 8)
        XCTAssertEqual(stats.share(of: stats.counts(in: stats.day)), 0.25)
        XCTAssertEqual(stats.counts(in: stats.day).leftClicks, 0)
        XCTAssertEqual(stats.counts(in: Period.day.interval(containing: before)).leftClicks, 2)
        XCTAssertEqual(stats.leftClicks, 2)
        XCTAssertEqual(stats.rightClicks, 1)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Period.calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func testDailyAverageOnlyUsesTheSevenDaysBeforeTheSelectedDate() {
        let selected = date(2026, 12, 9)
        var stats = Statistics(now: date(2026, 12, 1))
        stats.add(metres: 700, at: date(2026, 12, 1))
        stats.add(metres: 14, at: date(2026, 12, 2))
        stats.add(metres: 42, at: date(2026, 12, 4))
        stats.add(metres: 14, at: date(2026, 12, 8))
        stats.add(metres: 200, at: selected)
        stats.add(metres: 400, at: date(2026, 12, 10))

        XCTAssertEqual(stats.dailyAverage(before: selected), 10)
    }

    func testDailyAverageCountsBlankDaysAfterTheFirstRecord() {
        let first = date(2026, 12, 21)
        var stats = Statistics(now: first)
        stats.add(metres: 220, at: first)
        XCTAssertNil(stats.dailyAverage(before: first))

        stats.rollDay(at: date(2026, 12, 23))
        XCTAssertEqual(stats.dailyAverage(before: stats.day.start), 110)

        stats.rollDay(at: date(2026, 12, 29))
        XCTAssertNil(stats.dailyAverage(before: stats.day.start))
    }

    func testWeeklyRangeStartsMondayAndCanSpanTwoYears() {
        let sunday = date(2025, 12, 28)
        let monday = date(2025, 12, 29)
        let thursday = date(2026, 1, 1)
        let nextMonday = date(2026, 1, 5)
        var stats = Statistics(now: sunday)
        stats.add(metres: 1, at: sunday)
        stats.click(.left, at: monday)
        stats.add(metres: 2, at: monday)
        stats.add(metres: 4, at: thursday)
        stats.click(.right, at: thursday)
        stats.click(.left, at: nextMonday)
        stats.add(metres: 8, at: nextMonday)
        let week = Period.week.interval(containing: thursday)
        XCTAssertEqual(week.start, monday)
        XCTAssertEqual(week.end, nextMonday)
        XCTAssertEqual(Period.week.previous(before: week), date(2025, 12, 22))
        let counts = stats.counts(in: week)
        XCTAssertEqual(counts.metres, 6)
        XCTAssertEqual(counts.leftClicks, 1)
        XCTAssertEqual(counts.rightClicks, 1)
        XCTAssertEqual(stats.counts(in: Period.year.interval(containing: thursday)).metres, 12)
        XCTAssertEqual(stats.counts(in: Period.year.interval(containing: monday)).metres, 3)
        XCTAssertEqual(stats.counts(in: Period.day.interval(containing: monday)).leftClicks, 1)
        XCTAssertEqual(stats.firstDay, sunday)
    }

    func testLeapMonthHistoryAndEmptyDays() {
        let february = date(2024, 2, 1)
        let march = date(2024, 3, 1)
        var stats = Statistics(now: february)
        stats.click(.right, at: february)
        stats.add(metres: 10, at: date(2024, 2, 29))
        stats.click(.left, at: march)
        let month = Period.month.interval(containing: february)
        XCTAssertEqual(month.end, march)
        XCTAssertEqual(Period.month.previous(before: Period.month.interval(containing: march)), february)
        XCTAssertEqual(stats.counts(in: month).metres, 10)
        XCTAssertEqual(stats.counts(in: month).rightClicks, 1)
        XCTAssertEqual(stats.counts(in: month).leftClicks, 0)
        XCTAssertEqual(stats.counts(in: stats.day).leftClicks, 1)
        XCTAssertEqual(stats.counts(in: Period.day.interval(containing: date(2024, 2, 14))).metres, 0)
    }

    func testMigrationKeepsUndatedTotalsSeparateAndOnlyRunsOnce() throws {
        let suite = "OdomouseTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let oldDay = Period.day.interval(containing: date(2026, 1, 31))
        let next = oldDay.end
        let legacy: [String: Any] = ["day": ["start": oldDay.start.timeIntervalSinceReferenceDate,
                                             "duration": oldDay.duration],
                                     "today": 5, "total": 100, "leftClicks": 9, "rightClicks": 2]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        defaults.set(data, forKey: "statistics.v1")
        var stats = Statistics.load(from: defaults, now: next)
        XCTAssertEqual(stats.counts(in: oldDay).metres, 5)
        XCTAssertEqual(stats.counts(in: oldDay).leftClicks, 0)
        XCTAssertEqual(stats.today, 0)
        stats.click(.left, at: next)
        stats.add(metres: 3, at: next)
        stats.save(to: defaults)
        let restored = Statistics.load(from: defaults, now: next)
        XCTAssertEqual(restored.total, 103)
        XCTAssertEqual(restored.leftClicks, 10)
        XCTAssertEqual(restored.rightClicks, 2)
        let year = restored.counts(in: Period.year.interval(containing: next))
        XCTAssertEqual(year.metres, 8)
        XCTAssertEqual(year.leftClicks, 1)
        XCTAssertEqual(year.rightClicks, 0)
        XCTAssertEqual(defaults.data(forKey: "statistics.v1"), data)
    }

    func testRestoreSameDayAndNextDay() {
        let suite = "OdomouseTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date.now
        var stats = Statistics.load(from: defaults, now: now)
        stats.add(metres: 12.34, at: now)
        stats.click(.right)
        stats.save(to: defaults)
        XCTAssertEqual(Statistics.load(from: defaults, now: now), stats)
        let next = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        let restored = Statistics.load(from: defaults, now: next)
        XCTAssertEqual(restored.today, 0)
        XCTAssertEqual(restored.total, 12.34)
        XCTAssertEqual(restored.rightClicks, 1)
    }
}
