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

    /// Das Auto schaut immer in Richtung der aktuellen Straße und lenkt erst in der Kurve ein.
    func testCarTurnsInTheCornerNotBefore() {
        // 1 km nach Osten, dann 1 km nach Norden.
        let corner = c(0, 0.009)
        let geometry = RouteGeometry([c(0, 0), corner, c(0.009, 0.009)])
        let cornerDistance = Geo.distance(c(0, 0), corner)
        for before in [400.0, 80, 20, 5, 1, 0.1] {
            XCTAssertEqual(geometry.position(atDistance: cornerDistance - before).heading, 90, accuracy: 0.5, "\(before) m vor der Kurve")
        }
        let turning = geometry.position(atDistance: cornerDistance + 5).heading
        XCTAssertGreaterThan(turning, 10)
        XCTAssertLessThan(turning, 80)
        XCTAssertEqual(geometry.position(atDistance: cornerDistance + 11).heading, 0, accuracy: 0.5)
        XCTAssertEqual(geometry.position(atFraction: 1).heading, 0, accuracy: 0.5)
        XCTAssertEqual(geometry.position(atFraction: 0).heading, 90, accuracy: 0.5, "Auch am Start stimmt die Richtung")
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
}
