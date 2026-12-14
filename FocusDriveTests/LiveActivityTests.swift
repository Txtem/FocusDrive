import XCTest
@testable import FocusDrive

/// Was die Live Activity zeigt, auch wenn die App beim Ende der Fahrt nicht mehr läuft.
final class LiveActivityTests: XCTestCase {
    typealias State = DriveActivityAttributes.ContentState

    private let arrival = Date(timeIntervalSince1970: 10_000)

    func testDrivingBecomesArrivedWhenStale() {
        let state = State(phase: .driving, abortAt: nil)
        XCTAssertEqual(DriveActivityDisplay.resolve(state: state, arrival: arrival, isStale: false), .driving)
        XCTAssertEqual(DriveActivityDisplay.resolve(state: state, arrival: arrival, isStale: true), .arrived)
        XCTAssertEqual(DriveActivityDisplay.staleDate(state: state, arrival: arrival), arrival)
    }

    func testAwayBecomesAbortedAtTheAbortTime() {
        let abortAt = arrival.addingTimeInterval(-600)
        let state = State(phase: .away, abortAt: abortAt)
        XCTAssertEqual(DriveActivityDisplay.resolve(state: state, arrival: arrival, isStale: false), .away(abortAt: abortAt))
        XCTAssertEqual(DriveActivityDisplay.resolve(state: state, arrival: arrival, isStale: true), .aborted)
        XCTAssertEqual(DriveActivityDisplay.staleDate(state: state, arrival: arrival), abortAt)
    }

    func testAwayShortlyBeforeArrivalStillArrives() {
        // Abbruch erst nach der Ankunft: Die Ankunft gewinnt, wie in TripResolver.
        let state = State(phase: .away, abortAt: arrival.addingTimeInterval(10))
        XCTAssertEqual(DriveActivityDisplay.resolve(state: state, arrival: arrival, isStale: false), .driving)
        XCTAssertEqual(DriveActivityDisplay.resolve(state: state, arrival: arrival, isStale: true), .arrived)
        XCTAssertEqual(DriveActivityDisplay.staleDate(state: state, arrival: arrival), arrival)
    }

    func testFinalStatesIgnoreStaleness() {
        for stale in [false, true] {
            XCTAssertEqual(DriveActivityDisplay.resolve(state: State(phase: .arrived), arrival: arrival, isStale: stale), .arrived)
            XCTAssertEqual(DriveActivityDisplay.resolve(state: State(phase: .aborted), arrival: arrival, isStale: stale), .aborted)
        }
    }
}
