import Foundation
import MapKit

/// Autovervollständigung für die Ortssuche (MKLocalSearchCompleter).
final class SearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published private(set) var results: [MKLocalSearchCompletion] = []
    @Published private(set) var isSearching = false
    @Published private(set) var failed = false

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        completer.region = MapGeometry.defaultRegion
    }

    func bias(to coordinate: Coordinate) {
        completer.region = MKCoordinateRegion(center: coordinate.cl, latitudinalMeters: 300_000, longitudinalMeters: 300_000)
    }

    func update(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        failed = false
        if trimmed.isEmpty {
            completer.cancel()
            results = []
            isSearching = false
        } else {
            isSearching = true
            completer.queryFragment = trimmed
        }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        results = completer.results
        isSearching = false
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        results = []
        isSearching = false
        failed = true
    }
}

enum PlaceSearch {
    /// Macht aus einem Vorschlag einen Ort mit Koordinate.
    static func resolve(_ completion: MKLocalSearchCompletion) async throws -> Place {
        let request = MKLocalSearch.Request(completion: completion)
        let response = try await MKLocalSearch(request: request).start()
        guard let item = response.mapItems.first else {
            throw RouteError.noRoute
        }
        let name = item.name ?? completion.title
        return Place(name: name, coordinate: Coordinate(item.placemark.coordinate))
    }

    /// Name für einen per langem Druck gesetzten Punkt.
    static func name(for coordinate: Coordinate) async -> String {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemarks = try? await CLGeocoder().reverseGeocodeLocation(location, preferredLocale: Format.locale)
        guard let placemark = placemarks?.first else { return "Markierter Ort" }
        if let locality = placemark.locality {
            if let sub = placemark.subLocality, sub != locality {
                return "\(sub), \(locality)"
            }
            return locality
        }
        return placemark.name ?? placemark.administrativeArea ?? "Markierter Ort"
    }
}
