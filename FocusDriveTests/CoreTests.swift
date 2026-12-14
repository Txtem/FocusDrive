import XCTest
@testable import FocusDrive

final class RouteCodingTests: XCTestCase {
    func testRoundTripKeepsEveryBit() {
        let coordinates = [
            Coordinate(latitude: 52.520_008_123, longitude: 13.404_954_987),
            Coordinate(latitude: -33.868_820, longitude: 151.209_296),
            Coordinate(latitude: 0, longitude: -0.000_001),
        ]
        let data = RouteCoding.encode(coordinates)
        XCTAssertEqual(data.count, 3 * RouteCoding.bytesPerPoint)
        XCTAssertEqual(RouteCoding.decode(data), coordinates)
    }

    func testEmptyAndTruncatedData() {
        XCTAssertEqual(RouteCoding.decode(Data()), [])
        var data = RouteCoding.encode([Coordinate(latitude: 1, longitude: 2)])
        data.append(contentsOf: [0, 1, 2])
        XCTAssertEqual(RouteCoding.decode(data), [Coordinate(latitude: 1, longitude: 2)])
    }
}

final class GeoTests: XCTestCase {
    func testBerlinHamburgIsAbout255Kilometers() {
        let berlin = Coordinate(latitude: 52.52, longitude: 13.405)
        let hamburg = Coordinate(latitude: 53.551, longitude: 9.994)
        XCTAssertEqual(Geo.distance(berlin, hamburg), 255_000, accuracy: 3_000)
        XCTAssertEqual(Geo.distance(berlin, berlin), 0, accuracy: 0.001)
    }

    func testBearing() {
        let origin = Coordinate(latitude: 0, longitude: 0)
        XCTAssertEqual(Geo.bearing(origin, Coordinate(latitude: 1, longitude: 0)), 0, accuracy: 0.01)
        XCTAssertEqual(Geo.bearing(origin, Coordinate(latitude: 0, longitude: 1)), 90, accuracy: 0.01)
        XCTAssertEqual(Geo.bearing(origin, Coordinate(latitude: -1, longitude: 0)), 180, accuracy: 0.01)
        XCTAssertEqual(Geo.bearing(origin, Coordinate(latitude: 0, longitude: -1)), 270, accuracy: 0.01)
    }
}

final class FormatTests: XCTestCase {
    func testDistance() {
        XCTAssertEqual(Format.distance(648), "650 m")
        XCTAssertEqual(Format.distance(8_400), "8,4 km")
        XCTAssertEqual(Format.distance(286_400), "286 km")
        XCTAssertEqual(Format.distance(1_234_000), "1.234 km")
    }

    func testDuration() {
        XCTAssertEqual(Format.duration(20), "< 1 Min.")
        XCTAssertEqual(Format.duration(45 * 60), "45 Min.")
        XCTAssertEqual(Format.duration(3_600), "1 Std.")
        XCTAssertEqual(Format.duration(2 * 3_600 + 51 * 60), "2 Std. 51 Min.")
    }

    func testCountdown() {
        XCTAssertEqual(Format.countdown(0), "0:00")
        XCTAssertEqual(Format.countdown(0.2), "0:01")
        XCTAssertEqual(Format.countdown(125), "2:05")
        XCTAssertEqual(Format.countdown(3_725), "1:02:05")
    }

    func testPercentDaysAndDate() {
        XCTAssertEqual(Format.percent(1.0 / 7.0), "14 %")
        XCTAssertEqual(Format.days(1), "1 Tag")
        XCTAssertEqual(Format.days(3), "3 Tage")
        let date = Date(timeIntervalSince1970: 1_797_206_400) // 14.12.2026, 00:00 UTC
        XCTAssertEqual(Format.date(date, timeZone: TimeZone(identifier: "UTC")!), "Mo., 14. Dez. 2026")
    }

    func testClock() {
        let date = Date(timeIntervalSince1970: 17 * 3_600 + 42 * 60)
        XCTAssertEqual(Format.clock(date, timeZone: TimeZone(identifier: "UTC")!), "17:42")
    }
}
