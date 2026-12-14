import Foundation

/// Geografische Koordinate ohne Abhängigkeit von CoreLocation, damit die Logik testbar bleibt.
struct Coordinate: Hashable, Codable {
    var latitude: Double
    var longitude: Double
}

/// Ein benannter Ort: Start oder Ziel einer Fahrt.
struct Place: Hashable, Codable {
    var name: String
    var coordinate: Coordinate

    init(name: String, coordinate: Coordinate) {
        self.name = name
        self.coordinate = coordinate
    }

    init(name: String, latitude: Double, longitude: Double) {
        self.init(name: name, coordinate: Coordinate(latitude: latitude, longitude: longitude))
    }
}

/// Eine berechnete Straßenroute, so wie sie in der Fahrt gespeichert wird.
struct PlannedRoute: Equatable {
    /// Punkte der Polyline in Fahrtrichtung.
    var coordinates: [Coordinate]
    /// Länge laut Routenberechnung in Metern.
    var distance: Double
    /// Erwartete Fahrzeit in Sekunden. Das ist die Fokuszeit.
    var expectedTravelTime: TimeInterval
}

enum Geo {
    static let earthRadius = 6_371_000.0

    /// Großkreisentfernung in Metern (Haversine).
    static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, h.squareRoot()))
    }

    /// Anfangskurs von a nach b in Grad (0 = Norden, 90 = Osten).
    static func bearing(_ a: Coordinate, _ b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Winkel nahe `current`, der dieselbe Richtung wie `target` hat. Verhindert, dass das Auto
    /// beim Übergang von 359° auf 1° eine ganze Runde dreht.
    static func unwrappedAngle(_ target: Double, near current: Double) -> Double {
        var delta = (target - current).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        return current + delta
    }
}
