import CoreGraphics
import XCTest
@testable import FocusDrive

final class StreakTests: XCTestCase {
    private var berlin: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "de_DE")
        return calendar
    }

    /// 2026-06-15 12:00 in Berlin.
    private var today: Date {
        berlin.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 12))!
    }

    private func day(_ offset: Int, hour: Int = 18) -> Date {
        let base = berlin.date(byAdding: .day, value: offset, to: today)!
        return berlin.date(bySettingHour: hour, minute: 0, second: 0, of: base)!
    }

    private func current(_ offsets: [Int]) -> Int {
        Streaks.current(activeDays: Streaks.activeDays(offsets.map { day($0) }, calendar: berlin), today: today, calendar: berlin)
    }

    private func longest(_ dates: [Date], calendar: Calendar? = nil) -> Int {
        let calendar = calendar ?? berlin
        return Streaks.longest(activeDays: Streaks.activeDays(dates, calendar: calendar), calendar: calendar)
    }

    func testNoTripsNoStreak() {
        XCTAssertEqual(current([]), 0)
        XCTAssertEqual(longest([]), 0)
    }

    func testTodayCounts() {
        XCTAssertEqual(current([0]), 1)
        XCTAssertEqual(current([0, -1, -2]), 3)
    }

    func testStreakSurvivesUntilTodayIsOver() {
        // Heute noch nichts gefahren, gestern schon: Serie läuft noch.
        XCTAssertEqual(current([-1, -2]), 2)
    }

    func testMissedDayBreaksStreak() {
        XCTAssertEqual(current([-2, -3]), 0)
        XCTAssertEqual(current([0, -2, -3]), 1)
    }

    func testSeveralTripsOnOneDayCountOnce() {
        XCTAssertEqual(current([0, 0, 0]), 1)
        XCTAssertEqual(longest([day(0, hour: 8), day(0, hour: 20)]), 1)
    }

    func testLongestStreakFindsBestRun() {
        XCTAssertEqual(longest([-10, -9, -8, -5, -1, 0].map { day($0) }), 3)
        XCTAssertEqual(longest([-1, -3, -5].map { day($0) }), 1)
    }

    func testDaylightSavingSwitchDoesNotBreakStreak() {
        // Zeitumstellung in Deutschland am 29. März 2026 (23-Stunden-Tag).
        let dates = [28, 29, 30].map { berlin.date(from: DateComponents(year: 2026, month: 3, day: $0, hour: 1))! }
        XCTAssertEqual(longest(dates), 3)
        let afterDST = berlin.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 12))!
        XCTAssertEqual(Streaks.current(activeDays: Streaks.activeDays(dates, calendar: berlin), today: afterDST, calendar: berlin), 3)
    }

    func testDayBoundaryFollowsLocalTimeZone() {
        // 23:30 und 00:30 Berliner Zeit sind zwei Tage, in UTC aber derselbe Tag.
        let lateEvening = berlin.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 23, minute: 30))!
        let afterMidnight = berlin.date(from: DateComponents(year: 2026, month: 6, day: 11, hour: 0, minute: 30))!
        XCTAssertEqual(longest([lateEvening, afterMidnight]), 2)

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(Streaks.activeDays([lateEvening, afterMidnight], calendar: utc).count, 1)
    }
}

final class StatsSummaryTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "de_DE")
        return calendar
    }()

    private let berlin = Place(name: "Berlin", latitude: 52.5251, longitude: 13.3694)
    private let hamburg = Place(name: "Hamburg", latitude: 53.5530, longitude: 10.0069)
    private let hamburgNearby = Place(name: "Hamburg-St. Georg", latitude: 53.5555, longitude: 10.0120)
    private let bremen = Place(name: "Bremen", latitude: 53.0831, longitude: 8.8135)

    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 20))! }

    private func trip(_ from: Place, _ to: Place, _ status: TripStatus, daysAgo: Int, hours: Double, km: Double) -> TripRecord {
        let end = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now)!)!
        return TripRecord(
            status: status,
            startedAt: end.addingTimeInterval(-hours * 3_600),
            endedAt: end,
            start: from,
            destination: to,
            plannedDuration: hours * 3_600,
            distance: km * 1_000
        )
    }

    private var sample: [TripRecord] {
        [
            trip(berlin, hamburg, .arrived, daysAgo: 3, hours: 3, km: 282),
            trip(hamburg, bremen, .aborted, daysAgo: 2, hours: 1.5, km: 120),
            trip(hamburg, hamburgNearby, .arrived, daysAgo: 1, hours: 0.25, km: 2),
            trip(hamburgNearby, bremen, .arrived, daysAgo: 0, hours: 1.5, km: 120),
        ]
    }

    func testTotalsCountOnlyArrivals() {
        let summary = Stats.summary(trips: sample, now: now, calendar: calendar)
        XCTAssertEqual(summary.arrivedCount, 3)
        XCTAssertEqual(summary.abortedCount, 1)
        XCTAssertEqual(summary.totalFocus, (3 + 0.25 + 1.5) * 3_600, accuracy: 0.001)
        XCTAssertEqual(summary.totalDistance, (282 + 2 + 120) * 1_000, accuracy: 0.001)
    }

    func testAbortRate() {
        XCTAssertEqual(Stats.summary(trips: sample, now: now, calendar: calendar).abortRate ?? -1, 0.25, accuracy: 1e-9)
        XCTAssertNil(Stats.summary(trips: [], now: now, calendar: calendar).abortRate)
    }

    func testVisitedPlacesIncludeOriginAndMergeNearbyPlaces() {
        let places = Stats.visitedPlaces(trips: sample).map(\.name)
        // Berlin (Start), Hamburg, Bremen. "Hamburg-St. Georg" liegt unter 1 km von Hamburg entfernt.
        XCTAssertEqual(places, ["Berlin", "Hamburg", "Bremen"])
        XCTAssertEqual(Stats.summary(trips: sample, now: now, calendar: calendar).placesVisited, 3)
    }

    func testLongestTripAndStreaks() {
        let summary = Stats.summary(trips: sample, now: now, calendar: calendar)
        XCTAssertEqual(summary.longestTrip?.destination, hamburg)
        XCTAssertEqual(summary.currentStreak, 2, "Ankünfte gestern und heute; vorgestern nur ein Abbruch")
        XCTAssertEqual(summary.longestStreak, 2)
    }

    func testDailyBuckets() {
        let buckets = Stats.focusBuckets(trips: sample, period: .day, now: now, calendar: calendar)
        XCTAssertEqual(buckets.count, 14)
        XCTAssertEqual(buckets.last?.start, calendar.startOfDay(for: now))
        XCTAssertEqual(buckets.last?.seconds ?? 0, 1.5 * 3_600, accuracy: 0.001)
        XCTAssertEqual(buckets[buckets.count - 3].seconds, 0, "Abgebrochene Fahrten zählen nicht")
        XCTAssertEqual(buckets[buckets.count - 4].seconds, 3 * 3_600, accuracy: 0.001)
        XCTAssertEqual(buckets.reduce(0) { $0 + $1.seconds }, (3 + 0.25 + 1.5) * 3_600, accuracy: 0.001)
    }

    func testWeeklyAndMonthlyBucketsCoverEverything() {
        for period in [StatsPeriod.week, .month] {
            let buckets = Stats.focusBuckets(trips: sample, period: period, now: now, calendar: calendar)
            XCTAssertEqual(buckets.count, period.bucketCount)
            XCTAssertEqual(buckets.reduce(0) { $0 + $1.seconds }, (3 + 0.25 + 1.5) * 3_600, accuracy: 0.001)
            XCTAssertEqual(buckets, buckets.sorted { $0.start < $1.start })
        }
    }

    func testOldTripsFallOutOfTheDailyChart() {
        let old = trip(berlin, hamburg, .arrived, daysAgo: 30, hours: 2, km: 100)
        let buckets = Stats.focusBuckets(trips: [old], period: .day, now: now, calendar: calendar)
        XCTAssertEqual(buckets.reduce(0) { $0 + $1.seconds }, 0)
    }
}

final class GeometryHelperTests: XCTestCase {
    func testPointToSegmentDistance() {
        let a = CGPoint(x: 0, y: 0)
        let b = CGPoint(x: 10, y: 0)
        XCTAssertEqual(ScreenGeometry.distance(from: CGPoint(x: 5, y: 3), toSegment: a, b), 3, accuracy: 1e-9)
        XCTAssertEqual(ScreenGeometry.distance(from: CGPoint(x: -3, y: 4), toSegment: a, b), 5, accuracy: 1e-9)
        XCTAssertEqual(ScreenGeometry.distance(from: CGPoint(x: 13, y: 4), toSegment: a, b), 5, accuracy: 1e-9)
        XCTAssertEqual(ScreenGeometry.distance(from: CGPoint(x: 3, y: 4), toSegment: a, a), 5, accuracy: 1e-9)
    }

    func testSimplifierDropsPointsOnAStraightLine() {
        let line = (0...100).map { Coordinate(latitude: 0, longitude: Double($0) * 0.001) }
        let simplified = PolylineSimplifier.simplify(line, tolerance: 5)
        XCTAssertEqual(simplified, [line.first!, line.last!])
    }

    func testSimplifierKeepsRealCorners() {
        let corner = [
            Coordinate(latitude: 0, longitude: 0),
            Coordinate(latitude: 0, longitude: 0.01),
            Coordinate(latitude: 0.01, longitude: 0.01),
        ]
        XCTAssertEqual(PolylineSimplifier.simplify(corner, tolerance: 40), corner)
        XCTAssertEqual(PolylineSimplifier.simplify(Array(corner.prefix(2)), tolerance: 40).count, 2)
    }
}
