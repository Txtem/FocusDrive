import Foundation
import SwiftData

/// Eine Fokusfahrt. Orte sind als einfache Felder gespeichert (robuster als verschachtelte Codable-Typen).
@Model
final class Trip {
    var id: UUID = UUID()
    var statusRaw: String = TripStatus.driving.rawValue
    var startedAt: Date = Date()
    /// Erwartete Fahrzeit der Route in Sekunden = Fokuszeit.
    var plannedDuration: TimeInterval = 0
    /// 1 im Normalfall, 60 beim Debug-Zeitraffer.
    var timeScale: Double = 1
    /// Ankunft oder Abbruch.
    var endedAt: Date?
    /// "Woran arbeitest du?"
    var task: String?
    /// Streckenlänge laut Routenberechnung in Metern.
    var distance: Double = 0

    var startName: String = ""
    var startLatitude: Double = 0
    var startLongitude: Double = 0
    var destinationName: String = ""
    var destinationLatitude: Double = 0
    var destinationLongitude: Double = 0

    /// Polyline der Route, gepackt mit `RouteCoding`.
    @Attribute(.externalStorage) var routeData: Data = Data()

    /// Zeitpunkt, an dem die App während der Fahrt verlassen wurde (30-Sekunden-Regel).
    var leftAppAt: Date?
    /// Das Verlassen wurde als Sperren des Geräts erkannt.
    var leftByLocking: Bool = false

    init(start: Place, destination: Place, route: PlannedRoute, task: String?, startedAt: Date = .now, timeScale: Double = 1) {
        self.id = UUID()
        self.statusRaw = TripStatus.driving.rawValue
        self.startedAt = startedAt
        self.plannedDuration = route.expectedTravelTime
        self.timeScale = timeScale
        self.task = task
        self.distance = route.distance
        self.startName = start.name
        self.startLatitude = start.coordinate.latitude
        self.startLongitude = start.coordinate.longitude
        self.destinationName = destination.name
        self.destinationLatitude = destination.coordinate.latitude
        self.destinationLongitude = destination.coordinate.longitude
        self.routeData = RouteCoding.encode(route.coordinates)
    }

    var status: TripStatus {
        get { TripStatus(rawValue: statusRaw) ?? .aborted }
        set { statusRaw = newValue.rawValue }
    }

    var start: Place {
        Place(name: startName, latitude: startLatitude, longitude: startLongitude)
    }

    var destination: Place {
        Place(name: destinationName, latitude: destinationLatitude, longitude: destinationLongitude)
    }

    var routeCoordinates: [Coordinate] {
        RouteCoding.decode(routeData)
    }

    var clock: TripClock {
        TripClock(startedAt: startedAt, plannedDuration: plannedDuration, timeScale: timeScale, distance: distance)
    }

    func outcome(at now: Date) -> TripOutcome {
        guard status == .driving else {
            let end = endedAt ?? startedAt
            return status == .arrived ? .arrived(at: end) : .aborted(at: end)
        }
        return TripResolver.resolve(clock: clock, leftAppAt: leftAppAt, leftByLocking: leftByLocking, now: now)
    }

    var record: TripRecord {
        TripRecord(
            status: status,
            startedAt: startedAt,
            endedAt: endedAt,
            start: start,
            destination: destination,
            plannedDuration: plannedDuration,
            distance: distance
        )
    }
}
