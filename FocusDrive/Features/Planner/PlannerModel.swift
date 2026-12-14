import CoreLocation
import Foundation
import Observation

enum PlaceTarget: String, Identifiable {
    case start
    case destination

    var id: String { rawValue }
}

enum RouteState: Equatable {
    case idle
    case loading
    case ready(PlannedRoute)
    case failed(String)
}

/// Schlüssel für die Routenberechnung: Nur Koordinaten zählen, nicht der Name.
struct RouteRequestKey: Hashable {
    var start: Coordinate?
    var destination: Coordinate?
    var attempt: Int
}

@MainActor
@Observable
final class PlannerModel {
    /// Frei gewählter Start, nur relevant solange es noch keine Fahrt gab.
    var chosenStart: Place?
    var destination: Place?
    var routeState: RouteState = .idle
    var task: String = ""
    private(set) var attempt = 0
    /// Vorberechnete Linie für die Karte.
    private(set) var routeLine: [CLLocationCoordinate2D] = []

    var route: PlannedRoute? {
        if case .ready(let route) = routeState { return route }
        return nil
    }

    func loadRoute(from start: Place?, to destination: Place?) async {
        guard let start, let destination else {
            routeState = .idle
            routeLine = []
            return
        }
        routeState = .loading
        routeLine = []
        do {
            let route = try await RouteService.calculate(from: start, to: destination)
            if Task.isCancelled { return }
            routeLine = route.coordinates.map(\.cl)
            routeState = .ready(route)
        } catch {
            if Task.isCancelled { return }
            routeState = .failed(RouteError.from(error).message)
        }
    }

    func retry() {
        attempt += 1
    }

    func clearDestination() {
        destination = nil
    }

    /// Nach dem Losfahren: Planung leeren, damit nach der Fahrt neu geplant wird.
    func reset() {
        destination = nil
        task = ""
        routeState = .idle
        routeLine = []
    }

    /// Ersetzt den vorläufigen Namen eines per langem Druck gesetzten Orts, falls er noch aktuell ist.
    func rename(_ target: PlaceTarget, at coordinate: Coordinate, to name: String) {
        switch target {
        case .start:
            if chosenStart?.coordinate == coordinate { chosenStart?.name = name }
        case .destination:
            if destination?.coordinate == coordinate { destination?.name = name }
        }
    }
}
