import Odometer
import XCTest

final class DistanceComparisonTests: XCTestCase {
    func testWalksIncludeBothFivePercentBoundaries() {
        let bridge = DistanceComparison.walk(.seventeenArchBridge)
        XCTAssertFalse(DistanceComparison.options(for: 142.49).contains(bridge))
        XCTAssertEqual(DistanceComparison.options(for: 142.5).first, bridge)
        XCTAssertEqual(DistanceComparison.options(for: 157.5).first, bridge)
        XCTAssertFalse(DistanceComparison.options(for: 157.51).contains(bridge))
    }

    func testNearestWalkComesFirstWithCompletedWalkWinningTies() {
        let shanghai = DistanceComparison.walk(.luXunPark)
        let sydney = DistanceComparison.walk(.bondiToCoogee)
        XCTAssertEqual(Array(DistanceComparison.options(for: 5_872).prefix(3)),
                       [shanghai, sydney, .benchmark(.marathon)])
        XCTAssertEqual(DistanceComparison.options(for: 5_900).first, shanghai)
        XCTAssertEqual(DistanceComparison.options(for: 5_901).first, sydney)
    }

    func testEveryRouteHasOneTurnAndLeavesRoomForBenchmarks() {
        for route in DistanceComparison.Walk.allCases {
            let options = DistanceComparison.options(for: route.rawValue)
            XCTAssertEqual(options.first, .walk(route))
            XCTAssertEqual(Set(options).count, options.count)
            XCTAssertTrue(options.contains(.benchmark(.track)))
            XCTAssertTrue(options.contains(.benchmark(.pool)))
        }
        XCTAssertEqual(DistanceComparison.options(for: 5_000).prefix(2),
                       [.walk(.luXunHouse), .benchmark(.fiveK)])
    }

    func testUnmatchedDistancesKeepTheOriginalCycle() {
        XCTAssertEqual(DistanceComparison.options(for: 0), [.benchmark(.pool), .benchmark(.track)])
        XCTAssertEqual(DistanceComparison.options(for: 5_300), [
            .benchmark(.marathon), .benchmark(.hundredK), .benchmark(.pool),
            .benchmark(.track), .benchmark(.fiveK), .benchmark(.halfMarathon)
        ])
        XCTAssertEqual(DistanceComparison.options(for: 40_075_000).first, .benchmark(.equator))
    }

    func testRepeatedVisitsCycleThroughEveryOptionBeforeRepeating() {
        for metres in [0.0, 5_300, 5_872, 100_000] {
            let choices = DistanceComparison.options(for: metres)
            var last: DistanceComparison?
            for expected in choices + [choices[0]] {
                let index = DistanceComparison.nextIndex(for: metres, after: last)
                XCTAssertEqual(choices[index], expected)
                last = choices[index]
            }
        }
    }

    func testRotationTracksTheLastChoiceWhenRoutesChange() {
        let last = DistanceComparison.walk(.bondiToCoogee)
        // Sydney moves from second to first as the total passes 5.9 km.
        let reordered = DistanceComparison.options(for: 5_901)
        let next = DistanceComparison.nextIndex(for: 5_901, after: last)
        XCTAssertEqual(reordered[next], .walk(.luXunPark))
        // Once Sydney is outside the matching range, start at the new best match.
        XCTAssertEqual(DistanceComparison.nextIndex(for: 6_600, after: last), 0)
    }
}
