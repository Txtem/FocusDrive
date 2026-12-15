import XCTest
@testable import FocusDrive

final class TripClockTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func clock(duration: TimeInterval = 3_600, scale: Double = 1, distance: Double = 100_000) -> TripClock {
        TripClock(startedAt: t0, plannedDuration: duration, timeScale: scale, distance: distance)
    }

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    func testFractionFollowsElapsedTime() {
        let clock = clock()
        XCTAssertEqual(clock.fraction(at: at(-10)), 0)
        XCTAssertEqual(clock.fraction(at: at(0)), 0)
        XCTAssertEqual(clock.fraction(at: at(900)), 0.25, accuracy: 1e-9)
        XCTAssertEqual(clock.fraction(at: at(3_600)), 1)
        XCTAssertEqual(clock.fraction(at: at(99_999)), 1)
    }

    func testRemainingTimeDistanceAndArrival() {
        let clock = clock()
        XCTAssertEqual(clock.plannedArrival, at(3_600))
        XCTAssertEqual(clock.remainingTime(at: at(600)), 3_000, accuracy: 1e-9)
        XCTAssertEqual(clock.remainingDistance(at: at(1_800)), 50_000, accuracy: 1e-6)
        XCTAssertEqual(clock.remainingTime(at: at(5_000)), 0)
        XCTAssertEqual(clock.remainingDistance(at: at(5_000)), 0)
    }

    func testTimeLapseRunsSixtyTimesFaster() {
        let clock = clock(duration: 3_600, scale: 60)
        XCTAssertEqual(clock.effectiveDuration, 60, accuracy: 1e-9)
        XCTAssertEqual(clock.plannedArrival, at(60))
        XCTAssertEqual(clock.fraction(at: at(30)), 0.5, accuracy: 1e-9)
    }

    /// Kernanforderung: Kein Zähler, nur Zeitstempel. Dieselbe Uhrzeit ergibt immer dasselbe Ergebnis,
    /// egal ob die App dazwischen gesperrt oder neu gestartet wurde.
    func testSameInstantGivesSameStateAfterRestart() {
        let before = clock()
        let afterRestart = TripClock(startedAt: before.startedAt, plannedDuration: before.plannedDuration, timeScale: 1, distance: before.distance)
        let moment = at(2_345.6)
        XCTAssertEqual(before.fraction(at: moment), afterRestart.fraction(at: moment))
        XCTAssertEqual(before.remainingTime(at: moment), afterRestart.remainingTime(at: moment))
    }

    func testZeroDurationCountsAsArrived() {
        XCTAssertEqual(clock(duration: 0).fraction(at: t0), 1)
    }

    /// Nur die Uhrzeit entscheidet. Ob die App zwischendurch offen, gesperrt oder beendet war, spielt keine Rolle.
    func testArrivesExactlyAtThePlannedTime() {
        let clock = clock()
        XCTAssertFalse(clock.hasArrived(at: at(3_599)))
        XCTAssertTrue(clock.hasArrived(at: at(3_600)))
        XCTAssertTrue(clock.hasArrived(at: at(99_999)))
    }
}
