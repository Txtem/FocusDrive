import MapKit
import Observation

/// Aus den Fahrten abgeleitete Daten, die mehrere Ansichten brauchen: vereinfachte Routenlinien und
/// Kilometer je Land. Alles entsteht im Hintergrund aus den gespeicherten Routen und bleibt nur im Speicher.
@MainActor
@Observable
final class RouteLibrary {
    /// Vereinfachte Routen zum Zeichnen, je Fahrt.
    private(set) var lines: [UUID: [CLLocationCoordinate2D]] = [:]
    /// Meter je Land (ISO-Code), je Fahrt.
    private(set) var countryDistances: [UUID: [String: Double]] = [:]
    /// Länderdaten, sobald sie geladen sind.
    private(set) var atlas: CountryAtlas?

    @ObservationIgnored private var shapeCache: [String: [CountryShape]] = [:]

    /// Toleranz für die vereinfachte Darstellung in Metern.
    private static let drawingTolerance: Double = 40
    /// Große Inselstaaten haben Hunderte Flächen. Die kleinsten sieht man auf der Karte ohnehin nicht.
    private static let maximumShapes = 60

    func loadLines(of trips: [Trip]) async {
        let pending = trips
            .filter { lines[$0.id] == nil }
            .map { (id: $0.id, coordinates: $0.routeCoordinates) }
        guard !pending.isEmpty else { return }
        let tolerance = Self.drawingTolerance
        let simplified = await Task.detached(priority: .userInitiated) {
            pending.map { (id: $0.id, coordinates: PolylineSimplifier.simplify($0.coordinates, tolerance: tolerance)) }
        }.value
        var updated = lines
        for entry in simplified {
            updated[entry.id] = entry.coordinates.map(\.cl)
        }
        lines = updated
    }

    func loadCountries(of trips: [Trip]) async {
        if atlas == nil {
            atlas = await Task.detached(priority: .userInitiated) { CountryAtlas.shared }.value
        }
        guard let atlas else { return }
        let pending = trips
            .filter { countryDistances[$0.id] == nil }
            .map { (id: $0.id, coordinates: $0.routeCoordinates) }
        guard !pending.isEmpty else { return }
        let computed = await Task.detached(priority: .userInitiated) {
            pending.map { (id: $0.id, distances: atlas.distances(along: $0.coordinates)) }
        }.value
        var updated = countryDistances
        for entry in computed {
            updated[entry.id] = entry.distances
        }
        countryDistances = updated
    }

    /// Meter je besuchtem Land über alle angegebenen Fahrten.
    func distances(of trips: [Trip]) -> [String: Double] {
        var result: [String: Double] = [:]
        for trip in trips {
            result.merge(countryDistances[trip.id] ?? [:], uniquingKeysWith: +)
        }
        return result
    }

    /// Flächen eines Landes zum Zeichnen.
    func shapes(of code: String) -> [CountryShape] {
        if let cached = shapeCache[code] { return cached }
        guard let country = atlas?[code] else { return [] }
        let shapes = country.polygons.prefix(Self.maximumShapes).enumerated().map { index, polygon in
            CountryShape(id: "\(code)-\(index)", code: code, polygon: polygon.mapPolygon)
        }
        shapeCache[code] = shapes
        return shapes
    }
}

struct CountryShape: Identifiable {
    let id: String
    let code: String
    let polygon: MKPolygon
}

extension Country.Polygon {
    var mapPolygon: MKPolygon {
        func coordinates(_ ring: [SIMD2<Int32>]) -> [CLLocationCoordinate2D] {
            ring.map { Country.coordinate($0).cl }
        }
        let outer = coordinates(rings.first ?? [])
        let holes = rings.dropFirst().map { ring in
            let points = coordinates(ring)
            return MKPolygon(coordinates: points, count: points.count)
        }
        return MKPolygon(coordinates: outer, count: outer.count, interiorPolygons: Array(holes))
    }
}
