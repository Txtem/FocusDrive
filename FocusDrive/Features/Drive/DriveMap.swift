import MapKit
import SwiftUI

/// Was die Karte während der Fahrt zeigt.
enum DriveCamera {
    /// Das Auto bleibt in der Mitte.
    case follow
    /// Die ganze Route.
    case overview
    /// Frei verschoben, die Karte bleibt, wo sie ist.
    case free
}

/// Karte der laufenden Fahrt. Auto und Kamera werden bei jedem Bild neu aus der Uhrzeit berechnet,
/// dadurch gleitet die Fahrt gleichmäßig. (Die Kamera-Animationen von MapKit bremsen am Ende ab
/// und ergeben aneinandergereiht ein Ruckeln.)
struct DriveMap: UIViewRepresentable {
    let geometry: RouteGeometry
    let clock: TripClock
    let destination: Place
    @Binding var camera: DriveCamera
    /// Höhe des Panels, das unten über der Karte liegt.
    let bottomInset: CGFloat

    func makeCoordinator() -> DriveMapController {
        DriveMapController(geometry: geometry, clock: clock, destination: destination)
    }

    func makeUIView(context: Context) -> MKMapView {
        context.coordinator.start()
        return context.coordinator.mapView
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        context.coordinator.onFree = { camera = .free }
        context.coordinator.update(camera: camera, bottomInset: bottomInset)
    }

    static func dismantleUIView(_ uiView: MKMapView, coordinator: DriveMapController) {
        coordinator.stop()
    }
}

@MainActor
final class DriveMapController: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
    let mapView = MKMapView()
    /// Auto beim Folgen: steht fest auf dem Bildschirm, die Karte gleitet darunter.
    let carView = UIImageView()
    /// Auto sonst: hängt an der Karte, damit es beim Verschieben nicht verrutscht.
    private let carAnnotation = MKPointAnnotation()
    private let carAnnotationView = MKAnnotationView()
    private let carAnnotationImage = UIImageView()

    /// Wird aufgerufen, sobald die Karte von Hand verschoben wird.
    var onFree: () -> Void = {}

    private let geometry: RouteGeometry
    private let clock: TripClock
    private let route: MKPolyline
    private var traveled: [MKPolyline] = []
    private var traveledDistance = 0.0
    private var traveledAt = Date.distantPast

    private var displayLink: CADisplayLink?
    private(set) var camera = DriveCamera.follow
    private var follow: Bool { camera == .follow }
    private var bottomInset: CGFloat = 0

    /// Kamerahöhe beim Folgen in Metern, per Zwei-Finger-Zoom änderbar.
    private var followDistance: Double
    private let pinch = UIPinchGestureRecognizer()
    private let pan = UIPanGestureRecognizer()
    /// Läuft, während die Bewegung, die das Folgen beendet hat, noch andauert. Solange die Karte dem Auto folgt,
    /// verliert MapKit die eigene Wischgeste, deshalb verschiebt die App die Karte bei dieser ersten Bewegung selbst.
    private var isDragging = false
    /// Nachlaufen nach dem Loslassen, in Bildschirmpunkten pro Sekunde.
    private var glide: (velocity: CGPoint, at: Date)?
    private var pinchStartDistance = 0.0
    /// Zuletzt gesetzte Kamerahöhe; 0 = muss neu gesetzt werden.
    private var appliedDistance = 0.0
    /// Bildschirmpunkt, an dem MapKit die Kartenmitte zeigt.
    private var anchor = CGPoint.zero
    private var transition: (from: MKMapPoint, distance: Double, startedAt: Date)?

    private static let followRange = 600.0...150_000.0
    private static let transitionDuration = 0.8

    init(geometry: RouteGeometry, clock: TripClock, destination: Place) {
        self.geometry = geometry
        self.clock = clock
        let coordinates = geometry.coordinates.map(\.cl)
        route = MKPolyline(coordinates: coordinates, count: coordinates.count)
        // Im Zeitraffer weiter herauszoomen, damit die Karte beim schnellen Fahren nachladen kann.
        followDistance = 2_500 * max(1, clock.timeScale).squareRoot()
        super.init()

        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = .excludingAll
        mapView.preferredConfiguration = configuration
        mapView.delegate = self
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.showsCompass = false
        mapView.addOverlay(route, level: .aboveRoads)

        let flag = MKPointAnnotation()
        flag.title = destination.name
        flag.coordinate = destination.coordinate.cl
        mapView.addAnnotation(flag)

        let renderer = ImageRenderer(content: CarMarker())
        renderer.scale = 3
        carView.image = renderer.uiImage
        carView.sizeToFit()
        carView.isAccessibilityElement = true
        carView.accessibilityLabel = "Auto"
        carView.accessibilityIdentifier = "car"
        mapView.addSubview(carView)

        carAnnotationImage.image = carView.image
        carAnnotationImage.sizeToFit()
        carAnnotationImage.accessibilityLabel = "Auto"
        carAnnotationView.frame = carAnnotationImage.bounds
        carAnnotationView.addSubview(carAnnotationImage)
        carAnnotationView.annotation = carAnnotation
        // Sonst liest VoiceOver zusätzlich zum Auto eine „Stecknadel“ vor.
        carAnnotationView.isAccessibilityElement = false
        carAnnotationView.displayPriority = .required
        carAnnotationView.zPriority = .max
        carAnnotation.coordinate = geometry.position(atFraction: 0).coordinate.cl
        mapView.addAnnotation(carAnnotation)

        pinch.addTarget(self, action: #selector(pinched))
        pinch.delegate = self
        mapView.addGestureRecognizer(pinch)
        pan.addTarget(self, action: #selector(panned))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        mapView.addGestureRecognizer(pan)
        applyInteraction()
    }

    // MARK: - Steuerung

    func start() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        displayLink = link
        applyInteraction()
    }

    /// Der Display-Link hält den Controller fest, bis er hier beendet wird.
    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    func update(camera: DriveCamera, bottomInset: CGFloat) {
        if self.bottomInset != bottomInset {
            self.bottomInset = bottomInset
            mapView.layoutMargins.bottom = bottomInset
        }
        switchTo(camera)
    }

    private func switchTo(_ camera: DriveCamera) {
        guard self.camera != camera else { return }
        self.camera = camera
        glide = nil
        if camera != .free { isDragging = false }
        applyInteraction()
        switch camera {
        case .follow:
            transition = (MKMapPoint(mapView.centerCoordinate), mapView.camera.centerCoordinateDistance, .now)
        case .overview:
            transition = nil
            appliedDistance = 0
            showWholeRoute()
        case .free:
            transition = nil
            appliedDistance = 0
        }
    }

    /// Beim Folgen zoomt die App selbst (um das Auto herum), sonst gelten die normalen Gesten.
    private func applyInteraction() {
        mapView.isZoomEnabled = !follow
        mapView.isScrollEnabled = !follow && !isDragging
        carView.isHidden = !follow
        carAnnotationImage.isHidden = follow
        // Auch für VoiceOver gibt es immer nur ein Auto.
        carAnnotationView.accessibilityElementsHidden = follow
        carAnnotationImage.isAccessibilityElement = !follow
        carAnnotationImage.accessibilityIdentifier = follow ? nil : "car"
        // In der Gesamtansicht bewegt sich das Auto kaum, da genügen weniger Bilder.
        displayLink?.preferredFrameRateRange = camera == .overview
            ? CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
    }

    @objc private func panned(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            // Nur aus dem Folgen heraus verschiebt die App selbst, sonst arbeitet die normale Kartengeste.
            isDragging = follow
            moveFreely()
        case .changed where isDragging:
            drag(by: gesture.translation(in: mapView))
        case .ended, .cancelled, .failed:
            guard isDragging else { return }
            isDragging = false
            if gesture.state == .ended {
                glide = (gesture.velocity(in: mapView), .now)
            }
            applyInteraction()
        default:
            break
        }
        gesture.setTranslation(.zero, in: mapView)
    }

    /// Verschiebt die Karte um so viele Bildschirmpunkte.
    func drag(by translation: CGPoint) {
        let scale = mapPointsPerPoint
        let center = MKMapPoint(mapView.centerCoordinate)
        let moved = MKMapPoint(
            x: center.x - Double(translation.x) * scale,
            y: center.y - Double(translation.y) * scale
        )
        mapView.setCenter(moved.coordinate, animated: false)
    }

    /// Lässt die Karte nach dem Loslassen weich auslaufen, wie bei der normalen Geste.
    private func continueGlide(at date: Date) {
        guard let running = glide else { return }
        let elapsed = min(max(date.timeIntervalSince(running.at), 0), 0.1)
        guard elapsed > 0 else { return }
        drag(by: CGPoint(x: running.velocity.x * elapsed, y: running.velocity.y * elapsed))
        let decay = CGFloat(exp(-elapsed * 4))
        let velocity = CGPoint(x: running.velocity.x * decay, y: running.velocity.y * decay)
        glide = hypot(velocity.x, velocity.y) > 10 ? (velocity, date) : nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Ein neuer Finger hält die auslaufende Karte an.
        glide = nil
        return true
    }

    /// Ab jetzt gehört die Karte dem Finger: Sie folgt dem Auto nicht mehr, bis man zurückkehrt.
    func moveFreely() {
        guard camera != .free else { return }
        switchTo(.free)
        onFree()
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        if gesture.state == .began {
            if camera == .overview { moveFreely() }
            if isDragging {
                isDragging = false
                applyInteraction()
            }
        }
        guard follow, transition == nil else { return }
        if gesture.state == .began {
            pinchStartDistance = followDistance
        }
        guard pinchStartDistance > 0, gesture.scale > 0 else { return }
        let distance = pinchStartDistance / Double(gesture.scale)
        followDistance = min(max(distance, Self.followRange.lowerBound), Self.followRange.upperBound)
    }

    private func showWholeRoute() {
        guard let rect = MapGeometry.rect(for: geometry.coordinates, padding: 0.12, minimumMeters: 2_000) else { return }
        mapView.setVisibleMapRect(rect, animated: true)
    }

    // MARK: - Bild für Bild

    @objc private func step(_ link: CADisplayLink) {
        // Zeitpunkt, zu dem das Bild erscheint: gleichmäßige Schritte auch bei schwankender Rechenzeit.
        advance(to: Date.now.addingTimeInterval(link.targetTimestamp - CACurrentMediaTime()))
    }

    /// Stellt die Karte so ein, wie sie zum Zeitpunkt `date` aussehen muss.
    func advance(to date: Date) {
        guard mapView.bounds.width > 0, mapView.bounds.height > 0 else { return }
        let position = geometry.position(atFraction: clock.fraction(at: date))
        let rotation = CGAffineTransform(rotationAngle: CGFloat(position.heading * .pi / 180))
        drawTraveled(to: position, at: date)

        guard follow else {
            continueGlide(at: date)
            carAnnotation.coordinate = position.coordinate.cl
            carAnnotationImage.transform = rotation
            return
        }

        moveCamera(to: position.coordinate, at: date)
        let point = mapView.convert(position.coordinate.cl, toPointTo: mapView)
        // Beim Folgen steht das Auto exakt still, Rundungsfehler würden es zittern lassen.
        let settled = transition == nil && hypot(point.x - focus.x, point.y - focus.y) < 1
        carView.center = settled ? focus : point
        carView.transform = rotation
    }

    /// Mitte des sichtbaren Bereichs zwischen Statusleiste und Panel.
    var focus: CGPoint {
        let top = mapView.safeAreaInsets.top
        let bottom = mapView.bounds.height - mapView.safeAreaInsets.bottom - bottomInset
        return CGPoint(x: mapView.bounds.midX, y: (top + bottom) / 2)
    }

    private func moveCamera(to coordinate: Coordinate, at date: Date) {
        if appliedDistance == 0, transition == nil {
            setCamera(center: coordinate.cl, distance: followDistance)
        }
        let measured = mapView.convert(mapView.centerCoordinate, toPointTo: mapView)
        if hypot(measured.x - anchor.x, measured.y - anchor.y) > 0.5 {
            anchor = measured
        }

        let scale = mapPointsPerPoint
        let car = MKMapPoint(coordinate.cl)
        var center = MKMapPoint(
            x: car.x + Double(anchor.x - focus.x) * scale,
            y: car.y + Double(anchor.y - focus.y) * scale
        )
        var distance = followDistance
        if let running = transition {
            let t = min(max(date.timeIntervalSince(running.startedAt) / Self.transitionDuration, 0), 1)
            let eased = t * t * (3 - 2 * t)
            center = MKMapPoint(
                x: running.from.x + (center.x - running.from.x) * eased,
                y: running.from.y + (center.y - running.from.y) * eased
            )
            distance = running.distance * pow(followDistance / running.distance, eased)
            if t >= 1 { transition = nil }
        }

        if abs(distance - appliedDistance) > 0.5 {
            setCamera(center: center.coordinate, distance: distance)
        } else {
            mapView.setCenter(center.coordinate, animated: false)
        }
    }

    private func setCamera(center: CLLocationCoordinate2D, distance: Double) {
        mapView.camera = MKMapCamera(lookingAtCenter: center, fromDistance: distance, pitch: 0, heading: 0)
        appliedDistance = distance
    }

    /// Maßstab: MapKit-Kartenpunkte je Bildschirmpunkt.
    private var mapPointsPerPoint: Double {
        let y = mapView.bounds.midY
        let left = MKMapPoint(mapView.convert(CGPoint(x: 0, y: y), toCoordinateFrom: mapView))
        let right = MKMapPoint(mapView.convert(CGPoint(x: mapView.bounds.width, y: y), toCoordinateFrom: mapView))
        return (right.x - left.x) / Double(mapView.bounds.width)
    }

    /// Färbt den gefahrenen Teil grau. Die Linie muss nicht jedes Bild neu gezeichnet werden:
    /// Solange sie höchstens ein paar Punkte hinterherhinkt, verdeckt das Auto ihr Ende.
    private func drawTraveled(to position: RoutePosition, at date: Date) {
        let metersPerPoint = mapPointsPerPoint * MKMetersPerMapPointAtLatitude(position.coordinate.latitude)
        guard metersPerPoint > 0,
              position.distanceAlong - traveledDistance > 8 * metersPerPoint,
              date.timeIntervalSince(traveledAt) > 0.2,
              geometry.length > 0 else { return }
        traveledDistance = position.distanceAlong
        traveledAt = date

        let coordinates = geometry.split(atFraction: position.distanceAlong / geometry.length).traveled.map(\.cl)
        let line = MKPolyline(coordinates: coordinates, count: coordinates.count)
        mapView.addOverlay(line, level: .aboveRoads)
        traveled.append(line)
        // Die vorige Linie bleibt liegen, bis die neue sicher gezeichnet ist. Sonst blitzt die Route auf.
        if traveled.count > 2 {
            mapView.removeOverlay(traveled.removeFirst())
        }
    }

    // MARK: - MKMapViewDelegate

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
        let renderer = MKPolylineRenderer(polyline: line)
        renderer.strokeColor = line === route ? UIColor(Theme.route) : UIColor(white: 0.55, alpha: 1)
        renderer.lineWidth = 7
        renderer.lineCap = .round
        renderer.lineJoin = .round
        return renderer
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        if annotation === carAnnotation { return carAnnotationView }
        let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
        view.markerTintColor = UIColor(Theme.route)
        view.glyphImage = UIImage(systemName: "flag.checkered")
        view.displayPriority = .required
        return view
    }
}
