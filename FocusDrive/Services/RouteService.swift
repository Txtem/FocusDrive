import Foundation
import MapKit

enum RouteError: Error, Equatable {
    case noRoute
    case tooClose
    case throttled
    case network
    case other(String)

    var message: String {
        switch self {
        case .noRoute:
            return "Für diese Strecke gibt es keine Straßenroute."
        case .tooClose:
            return "Das Ziel liegt zu nah am Start."
        case .throttled:
            return "Zu viele Routenanfragen. Warte einen Moment."
        case .network:
            return "Keine Verbindung zum Routendienst."
        case .other(let text):
            return "Route konnte nicht berechnet werden. \(text)"
        }
    }

    static func from(_ error: Error) -> RouteError {
        if let routeError = error as? RouteError { return routeError }
        if let mkError = error as? MKError {
            switch mkError.code {
            case .directionsNotFound, .placemarkNotFound:
                return .noRoute
            case .loadingThrottled:
                return .throttled
            case .serverFailure:
                return .network
            default:
                break
            }
        }
        if (error as NSError).domain == NSURLErrorDomain {
            return .network
        }
        return .other(error.localizedDescription)
    }
}

/// Berechnet ausschließlich echte Straßenrouten über MKDirections. Es gibt keinen Luftlinien-Ersatz.
enum RouteService {
    /// Unterhalb dieser Luftlinie wird gar nicht erst gefragt.
    static let minimumDistance: Double = 200

    static func calculate(from start: Place, to destination: Place) async throws -> PlannedRoute {
        if Geo.distance(start.coordinate, destination.coordinate) < minimumDistance {
            throw RouteError.tooClose
        }

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: start.coordinate.cl))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate.cl))
        request.transportType = .automobile
        request.requestsAlternateRoutes = false

        do {
            let response = try await MKDirections(request: request).calculate()
            guard let route = response.routes.first, route.polyline.pointCount >= 2 else {
                throw RouteError.noRoute
            }
            if route.distance < minimumDistance {
                throw RouteError.tooClose
            }
            return PlannedRoute(
                coordinates: route.polyline.coordinateArray.map(Coordinate.init),
                distance: route.distance,
                expectedTravelTime: route.expectedTravelTime
            )
        } catch {
            throw RouteError.from(error)
        }
    }
}
