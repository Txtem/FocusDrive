import XCTest
@testable import FocusDrive

final class LocationRuleTests: XCTestCase {
    private let berlin = Place(name: "Berlin", latitude: 52.52, longitude: 13.405)
    private let hamburg = Place(name: "Hamburg", latitude: 53.551, longitude: 9.994)
    private let bremen = Place(name: "Bremen", latitude: 53.079, longitude: 8.801)
    private let kiel = Place(name: "Kiel", latitude: 54.323, longitude: 10.123)

    private func trip(_ start: Place, _ destination: Place, _ status: TripStatus, startedAt minute: Double, endedAt endMinute: Double? = nil) -> TripRecord {
        TripRecord(
            status: status,
            startedAt: Date(timeIntervalSince1970: minute * 60),
            endedAt: endMinute.map { Date(timeIntervalSince1970: $0 * 60) },
            start: start,
            destination: destination
        )
    }

    func testWithoutTripsStartIsFreeAndThereIsNoLocation() {
        XCTAssertNil(LocationRule.currentPlace(trips: []))
        XCTAssertTrue(LocationRule.isStartSelectable(trips: []))
        XCTAssertEqual(LocationRule.startForNewTrip(trips: [], chosen: kiel), kiel)
    }

    func testRunningFirstTripKeepsMeAtTheStart() {
        let trips = [trip(berlin, hamburg, .driving, startedAt: 0)]
        XCTAssertEqual(LocationRule.currentPlace(trips: trips), berlin)
        XCTAssertFalse(LocationRule.isStartSelectable(trips: trips))
    }

    func testAbortedFirstTripKeepsMeAtTheStartAndFixesIt() {
        let trips = [trip(berlin, hamburg, .aborted, startedAt: 0, endedAt: 20)]
        XCTAssertEqual(LocationRule.currentPlace(trips: trips), berlin)
        XCTAssertFalse(LocationRule.isStartSelectable(trips: trips))
        XCTAssertEqual(LocationRule.startForNewTrip(trips: trips, chosen: kiel), berlin, "Ein gewählter Start wird ignoriert")
    }

    func testArrivalMovesMeToTheDestination() {
        let trips = [trip(berlin, hamburg, .arrived, startedAt: 0, endedAt: 180)]
        XCTAssertEqual(LocationRule.currentPlace(trips: trips), hamburg)
    }

    func testAbortAfterArrivalDoesNotMoveMe() {
        let trips = [
            trip(berlin, hamburg, .arrived, startedAt: 0, endedAt: 180),
            trip(hamburg, bremen, .aborted, startedAt: 200, endedAt: 230),
        ]
        XCTAssertEqual(LocationRule.currentPlace(trips: trips), hamburg)
    }

    func testRunningTripDoesNotMoveMeYet() {
        let trips = [
            trip(berlin, hamburg, .arrived, startedAt: 0, endedAt: 180),
            trip(hamburg, kiel, .driving, startedAt: 200),
        ]
        XCTAssertEqual(LocationRule.currentPlace(trips: trips), hamburg)
    }

    func testLatestArrivalWinsRegardlessOfOrder() {
        let trips = [
            trip(hamburg, bremen, .arrived, startedAt: 200, endedAt: 300),
            trip(berlin, hamburg, .arrived, startedAt: 0, endedAt: 180),
        ]
        XCTAssertEqual(LocationRule.currentPlace(trips: trips), bremen)
    }
}
