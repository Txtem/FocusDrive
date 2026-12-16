import Foundation

/// Position des Autos auf der Route.
struct RoutePosition: Equatable {
    var coordinate: Coordinate
    /// Fahrtrichtung in Grad, 0 = Norden, im Uhrzeigersinn.
    var heading: Double
    /// Zurückgelegte Strecke entlang der Polyline in Metern.
    var distanceAlong: Double
}

/// Eine Polyline mit vorberechneten Teilstrecken. Positionen werden nach Streckenlänge
/// interpoliert, nicht nach Punktindex: Dicht gesetzte Punkte in Städten verfälschen das Tempo nicht.
struct RouteGeometry {
    let coordinates: [Coordinate]
    /// `cumulative[i]` = Strecke vom Start bis Punkt i in Metern.
    let cumulative: [Double]

    /// So viele Meter nach einem Knick ist das Auto fertig eingelenkt. Es dreht sich nie schon vor der Kurve.
    static let turningLength: Double = 10

    init(_ coordinates: [Coordinate]) {
        self.coordinates = coordinates
        var cumulative: [Double] = []
        cumulative.reserveCapacity(coordinates.count)
        var total = 0.0
        for (index, coordinate) in coordinates.enumerated() {
            if index > 0 {
                total += Geo.distance(coordinates[index - 1], coordinate)
            }
            cumulative.append(total)
        }
        self.cumulative = cumulative
    }

    var length: Double { cumulative.last ?? 0 }

    func position(atFraction fraction: Double) -> RoutePosition {
        position(atDistance: min(max(fraction, 0), 1) * length)
    }

    func position(atDistance distance: Double) -> RoutePosition {
        guard let first = coordinates.first else {
            return RoutePosition(coordinate: Coordinate(latitude: 0, longitude: 0), heading: 0, distanceAlong: 0)
        }
        guard coordinates.count >= 2, length > 0 else {
            return RoutePosition(coordinate: first, heading: 0, distanceAlong: 0)
        }
        let d = min(max(distance, 0), length)
        let (coordinate, _) = locate(d)
        return RoutePosition(coordinate: coordinate, heading: heading(atDistance: d), distanceAlong: d)
    }

    /// Teilt die Route an der Position in gefahrenen und verbleibenden Teil.
    /// Beide Teile enthalten den Teilungspunkt, damit die Linien nahtlos aneinander stoßen.
    func split(atFraction fraction: Double) -> (traveled: [Coordinate], remaining: [Coordinate]) {
        guard coordinates.count >= 2, length > 0 else { return ([], coordinates) }
        let d = min(max(fraction, 0), 1) * length
        let (point, index) = locate(d)
        var traveled = Array(coordinates[0...index])
        traveled.append(point)
        var remaining = [point]
        if index + 1 < coordinates.count {
            remaining.append(contentsOf: coordinates[(index + 1)...])
        }
        return (traveled, remaining)
    }

    /// Punkt bei Strecke `d` und Index des Segmentanfangs.
    private func locate(_ d: Double) -> (Coordinate, Int) {
        // Binärsuche: größtes i mit cumulative[i] <= d, höchstens vorletzter Punkt.
        var low = 0
        var high = coordinates.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if cumulative[mid] <= d { low = mid } else { high = mid }
        }
        let segmentLength = cumulative[low + 1] - cumulative[low]
        let t = segmentLength > 0 ? (d - cumulative[low]) / segmentLength : 0
        let a = coordinates[low]
        let b = coordinates[low + 1]
        let point = Coordinate(
            latitude: a.latitude + (b.latitude - a.latitude) * t,
            longitude: a.longitude + (b.longitude - a.longitude) * t
        )
        return (point, low)
    }

    /// Richtung der Straße, auf der das Auto gerade ist: vom Punkt kurz hinter dem Auto bis zum Auto.
    private func heading(atDistance d: Double) -> Double {
        let current = locate(d).0
        let behind = locate(max(0, d - Self.turningLength)).0
        if Geo.distance(behind, current) > 0.01 {
            return Geo.bearing(behind, current)
        }
        // Ganz am Anfang: Richtung des ersten Stücks mit Länge.
        let index = cumulative.firstIndex { $0 > d } ?? coordinates.count - 1
        return Geo.bearing(coordinates[index - 1], coordinates[index])
    }
}
