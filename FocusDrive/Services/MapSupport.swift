import CoreLocation
import MapKit

extension Coordinate {
    init(_ c: CLLocationCoordinate2D) {
        self.init(latitude: c.latitude, longitude: c.longitude)
    }

    var cl: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension MKMultiPoint {
    /// Alle Punkte der Polyline als Koordinaten.
    var coordinateArray: [CLLocationCoordinate2D] {
        let count = pointCount
        guard count > 0 else { return [] }
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: count)
        getCoordinates(&coords, range: NSRange(location: 0, length: count))
        return coords
    }
}

enum MapGeometry {
    /// Kartenausschnitt Deutschland als Ausgangsansicht.
    static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 51.1657, longitude: 10.4515),
        span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 9)
    )

    /// Rechteck um alle Koordinaten, mit Rand und Mindestgröße.
    static func rect(for coordinates: [Coordinate], padding: Double = 0.2, minimumMeters: Double = 15_000) -> MKMapRect? {
        guard let first = coordinates.first else { return nil }
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity
        for c in coordinates {
            let p = MKMapPoint(c.cl)
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        var rect = MKMapRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        let minSize = minimumMeters * MKMapPointsPerMeterAtLatitude(first.latitude)
        if rect.size.width < minSize {
            rect = rect.insetBy(dx: -(minSize - rect.size.width) / 2, dy: 0)
        }
        if rect.size.height < minSize {
            rect = rect.insetBy(dx: 0, dy: -(minSize - rect.size.height) / 2)
        }
        return rect.insetBy(dx: -rect.size.width * padding, dy: -rect.size.height * padding)
    }
}
