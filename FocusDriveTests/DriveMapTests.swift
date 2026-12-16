import MapKit
import XCTest
@testable import FocusDrive

/// Die Karte muss gleiten: Bei jedem Bild bewegt sie sich um (fast) dieselbe kleine Strecke.
@MainActor
final class DriveMapTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private var window: UIWindow!

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
    }

    private func makeController() throws -> DriveMapController {
        // 100 km nach Norden in einer Stunde, also 100 km/h.
        let coordinates = (0...900).map { Coordinate(latitude: 52 + Double($0) * 0.001, longitude: 10) }
        let geometry = RouteGeometry(coordinates)
        let clock = TripClock(startedAt: t0, plannedDuration: 3_600, timeScale: 1, distance: geometry.length)
        let controller = DriveMapController(
            geometry: geometry,
            clock: clock,
            destination: Place(name: "Ziel", latitude: 52.9, longitude: 10)
        )
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        controller.mapView.frame = host.view.bounds
        host.view.addSubview(controller.mapView)
        controller.update(camera: .follow, bottomInset: 330)
        host.view.layoutIfNeeded()
        return controller
    }

    private func settle(_ controller: DriveMapController, at date: Date) {
        for _ in 0..<10 {
            controller.advance(to: date)
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
    }

    func testMapGlidesEvenlyFromFrameToFrame() throws {
        let controller = try makeController()
        let begin = t0.addingTimeInterval(600)
        settle(controller, at: begin)

        // Ein fester Ort auf der Karte muss gleichmäßig nach unten wandern, während das Auto nach Norden fährt.
        let landmark = CLLocationCoordinate2D(latitude: 52.15, longitude: 10)
        var heights: [Double] = []
        for frame in 0...120 {
            controller.advance(to: begin.addingTimeInterval(Double(frame) / 60))
            heights.append(Double(controller.mapView.convert(landmark, toPointTo: controller.mapView).y))
        }
        let steps = zip(heights.dropFirst(), heights).map { $0 - $1 }
        let mean = steps.reduce(0, +) / Double(steps.count)
        XCTAssertGreaterThan(mean, 0.05, "Karte bewegt sich nicht")
        for step in steps {
            XCTAssertEqual(step, mean, accuracy: mean * 0.3, "Ruckler: ungleich großer Schritt")
        }
    }

    func testCarStaysInTheMiddleOfTheVisibleArea() throws {
        let controller = try makeController()
        let begin = t0.addingTimeInterval(600)
        settle(controller, at: begin)
        for frame in 0...60 {
            controller.advance(to: begin.addingTimeInterval(Double(frame) / 60))
            XCTAssertEqual(controller.carView.center, controller.focus)
        }
        XCTAssertLessThan(controller.focus.y, controller.mapView.bounds.midY, "Das Panel verdeckt sonst das Auto")
    }

    func testFreelyMovedMapStaysWhereItIs() throws {
        let controller = try makeController()
        let begin = t0.addingTimeInterval(600)
        settle(controller, at: begin)

        var reported = false
        controller.onFree = { reported = true }
        controller.moveFreely()
        XCTAssertTrue(reported, "Die Oberfläche muss den Zurück-Knopf zeigen")
        XCTAssertEqual(controller.camera, .free)
        XCTAssertTrue(controller.mapView.isScrollEnabled)
        XCTAssertTrue(controller.mapView.isZoomEnabled)

        // Nach rechts ziehen schiebt die Karte nach rechts, ihre Mitte wandert also nach Westen.
        let landmark = controller.mapView.centerCoordinate
        let before = controller.mapView.convert(landmark, toPointTo: controller.mapView)
        controller.drag(by: CGPoint(x: 80, y: 50))
        let after = controller.mapView.convert(landmark, toPointTo: controller.mapView)
        XCTAssertEqual(after.x - before.x, 80, accuracy: 1)
        XCTAssertEqual(after.y - before.y, 50, accuracy: 1)

        let moved = CLLocationCoordinate2D(latitude: 52.5, longitude: 10.2)
        controller.mapView.setCenter(moved, animated: false)
        settle(controller, at: begin.addingTimeInterval(60))
        XCTAssertEqual(controller.mapView.centerCoordinate.latitude, 52.5, accuracy: 0.001)
        XCTAssertEqual(controller.mapView.centerCoordinate.longitude, 10.2, accuracy: 0.001)

        // Zurück zum Auto.
        controller.update(camera: .follow, bottomInset: 330)
        for _ in 0..<30 {
            controller.advance(to: Date())
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        let later = begin.addingTimeInterval(120)
        settle(controller, at: later)
        XCTAssertFalse(controller.carView.isHidden)
        XCTAssertEqual(controller.carView.center, controller.focus)
        XCTAssertEqual(controller.mapView.centerCoordinate.longitude, 10, accuracy: 0.001)
    }
}
