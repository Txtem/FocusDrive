import XCTest
@testable import FocusDrive

final class RouteGeometryTests: XCTestCase {
    private func c(_ lat: Double, _ lon: Double) -> Coordinate {
        Coordinate(latitude: lat, longitude: lon)
    }

    func testMidpointOfStraightRouteNorth() {
        let geometry = RouteGeometry([c(0, 0), c(1, 0)])
        let middle = geometry.position(atFraction: 0.5)
        XCTAssertEqual(middle.coordinate.latitude, 0.5, accuracy: 1e-9)
        XCTAssertEqual(middle.coordinate.longitude, 0, accuracy: 1e-9)
        XCTAssertEqual(middle.heading, 0, accuracy: 0.5)
        XCTAssertEqual(middle.distanceAlong, geometry.length / 2, accuracy: 0.001)
    }

    func testHeadingEastAndSouthWest() {
        XCTAssertEqual(RouteGeometry([c(0, 0), c(0, 1)]).position(atFraction: 0.3).heading, 90, accuracy: 0.5)
        XCTAssertEqual(RouteGeometry([c(0, 0), c(-1, -1)]).position(atFraction: 0.3).heading, 225, accuracy: 0.5)
    }

    /// Kernanforderung: Die Position folgt der Streckenlänge, nicht der Anzahl der Punkte.
    func testInterpolatesByLengthNotByPointIndex() {
        // Kurzes erstes Segment (~111 m), langes zweites (~1002 m).
        let geometry = RouteGeometry([c(0, 0), c(0, 0.001), c(0, 0.01)])
        let half = geometry.position(atFraction: 0.5)
        // Nach Index läge die Hälfte bei Punkt 2 (lon 0.001). Nach Länge deutlich weiter östlich.
        XCTAssertEqual(half.coordinate.longitude, 0.005, accuracy: 0.0001)
        XCTAssertEqual(geometry.length, Geo.distance(c(0, 0), c(0, 0.01)), accuracy: 0.5)
    }

    func testFractionIsClamped() {
        let geometry = RouteGeometry([c(10, 10), c(10.5, 10.5), c(11, 11)])
        XCTAssertEqual(geometry.position(atFraction: -0.5).coordinate, c(10, 10))
        XCTAssertEqual(geometry.position(atFraction: 1.7).coordinate, c(11, 11))
        XCTAssertEqual(geometry.position(atFraction: 1).coordinate, c(11, 11))
    }

    func testDuplicatePointsDoNotBreakAnything() {
        let geometry = RouteGeometry([c(0, 0), c(0, 0), c(0, 1), c(0, 1), c(1, 1)])
        for step in 0...20 {
            let position = geometry.position(atFraction: Double(step) / 20)
            XCTAssertFalse(position.coordinate.latitude.isNaN)
            XCTAssertFalse(position.heading.isNaN)
        }
        XCTAssertEqual(geometry.position(atFraction: 0.25).heading, 90, accuracy: 0.5)
    }

    func testHeadingLooksAheadAcrossCorners() {
        // 1 km nach Osten, dann 1 km nach Norden. Kurz vor der Ecke zeigt die Richtung schon nach Nordosten.
        let corner = c(0, 0.009)
        let geometry = RouteGeometry([c(0, 0), corner, c(0.009, 0.009)])
        let beforeCorner = geometry.position(atDistance: Geo.distance(c(0, 0), corner) - 40)
        XCTAssertGreaterThan(beforeCorner.heading, 5)
        XCTAssertLessThan(beforeCorner.heading, 85)
        let atEnd = geometry.position(atFraction: 1)
        XCTAssertEqual(atEnd.heading, 0, accuracy: 0.5, "Am Ziel zeigt das Auto in Richtung des letzten Stücks")
    }

    func testSplitMeetsAtTheCar() {
        let geometry = RouteGeometry([c(0, 0), c(0, 1), c(1, 1), c(1, 2)])
        let car = geometry.position(atFraction: 0.4).coordinate
        let split = geometry.split(atFraction: 0.4)
        XCTAssertEqual(split.traveled.first, c(0, 0))
        XCTAssertEqual(split.traveled.last, car)
        XCTAssertEqual(split.remaining.first, car)
        XCTAssertEqual(split.remaining.last, c(1, 2))
        XCTAssertEqual(split.traveled.count + split.remaining.count, geometry.coordinates.count + 2)
    }

    func testDegenerateRoutes() {
        XCTAssertEqual(RouteGeometry([]).length, 0)
        let single = RouteGeometry([c(5, 5)])
        XCTAssertEqual(single.position(atFraction: 0.5).coordinate, c(5, 5))
        XCTAssertEqual(single.split(atFraction: 0.5).remaining, [c(5, 5)])
    }

    func testUnwrappedAngleTakesShortWay() {
        XCTAssertEqual(Geo.unwrappedAngle(1, near: 359), 361, accuracy: 1e-9)
        XCTAssertEqual(Geo.unwrappedAngle(359, near: 1), -1, accuracy: 1e-9)
        XCTAssertEqual(Geo.unwrappedAngle(90, near: 720), 810, accuracy: 1e-9)
    }
}
