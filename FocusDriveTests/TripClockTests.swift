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
}

final class TripResolverTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private var clock: TripClock {
        TripClock(startedAt: t0, plannedDuration: 600, timeScale: 1, distance: 10_000)
    }

    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    private func resolve(left: TimeInterval? = nil, locked: Bool = false, now: TimeInterval) -> TripOutcome {
        TripResolver.resolve(clock: clock, leftAppAt: left.map(at), leftByLocking: locked, now: at(now))
    }

    func testDrivingWhileTimeRemains() {
        XCTAssertEqual(resolve(now: 300), .driving)
    }

    func testArrivalUsesPlannedArrivalNotTheMomentOfChecking() {
        XCTAssertEqual(resolve(now: 5_000), .arrived(at: at(600)))
        XCTAssertEqual(resolve(now: 600), .arrived(at: at(600)))
    }

    func testAppSwitchAbortsAfterThirtySeconds() {
        XCTAssertEqual(resolve(left: 100, now: 129), .driving)
        XCTAssertEqual(resolve(left: 100, now: 130), .aborted(at: at(130)))
        XCTAssertEqual(resolve(left: 100, now: 4_000), .aborted(at: at(130)), "Auch beim späten Prüfen zählt der Abbruchzeitpunkt")
    }

    func testLockingNeverAborts() {
        XCTAssertEqual(resolve(left: 100, locked: true, now: 400), .driving)
        XCTAssertEqual(resolve(left: 100, locked: true, now: 9_000), .arrived(at: at(600)))
    }

    func testArrivalWithinGraceWins() {
        // App 10 s vor Ankunft verlassen, erst lange danach zurück: angekommen.
        XCTAssertEqual(resolve(left: 590, now: 2_000), .arrived(at: at(600)))
    }

    func testAbortBeforeArrivalWins() {
        // 40 s vor Ankunft verlassen: Abbruch nach 30 s kommt vor der Ankunft.
        XCTAssertEqual(resolve(left: 560, now: 2_000), .aborted(at: at(590)))
    }
}

final class AwayPolicyTests: XCTestCase {
    func testProtectedDataGoneMeansLocked() {
        XCTAssertEqual(AwayPolicy.decide(protectedDataAvailable: false, hasPasscode: true, quickTransition: false), .locked)
    }

    func testWithPasscodeQuickTransitionWaitsForConfirmation() {
        XCTAssertEqual(AwayPolicy.decide(protectedDataAvailable: true, hasPasscode: true, quickTransition: true), .probablyLocked)
        XCTAssertEqual(AwayPolicy.decide(protectedDataAvailable: true, hasPasscode: true, quickTransition: false), .switchedApp)
    }

    func testWithoutPasscodeOnlyTheHeuristicCounts() {
        XCTAssertEqual(AwayPolicy.decide(protectedDataAvailable: true, hasPasscode: false, quickTransition: true), .locked)
        XCTAssertEqual(AwayPolicy.decide(protectedDataAvailable: true, hasPasscode: false, quickTransition: false), .switchedApp)
    }

    func testLateLockSignalIsIgnored() {
        let left = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(AwayPolicy.acceptsLockSignal(leftAt: left, signalAt: left.addingTimeInterval(10)))
        XCTAssertFalse(AwayPolicy.acceptsLockSignal(leftAt: left, signalAt: left.addingTimeInterval(25)))
    }
}
