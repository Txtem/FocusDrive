import Foundation

enum TripStatus: String, Codable {
    case driving
    case arrived
    case aborted
}

/// Die für die Standort-Regel nötigen Daten einer Fahrt, unabhängig von SwiftData.
struct TripRecord: Equatable {
    var status: TripStatus
    var startedAt: Date
    var endedAt: Date?
    var start: Place
    var destination: Place
    /// Erwartete Fahrzeit = Fokuszeit.
    var plannedDuration: TimeInterval = 0
    /// Strecke in Metern.
    var distance: Double = 0
}

/// Wo bin ich gerade, und darf ich den Start noch frei wählen?
///
/// - Der Standort ist das Ziel der zuletzt angekommenen Fahrt.
/// - Gibt es keine Ankunft, ist es der Start der allerersten Fahrt
///   (auch wenn diese abgebrochen wurde oder noch läuft).
/// - Gibt es noch gar keine Fahrt, ist der Start frei wählbar.
enum LocationRule {
    static func currentPlace(trips: [TripRecord]) -> Place? {
        let lastArrival = trips
            .filter { $0.status == .arrived }
            .max { ($0.endedAt ?? $0.startedAt) < ($1.endedAt ?? $1.startedAt) }
        if let lastArrival {
            return lastArrival.destination
        }
        return trips.min { $0.startedAt < $1.startedAt }?.start
    }

    static func isStartSelectable(trips: [TripRecord]) -> Bool {
        trips.isEmpty
    }

    /// Start für die nächste Fahrt: frei gewählt nur vor der allerersten Fahrt, sonst fest.
    static func startForNewTrip(trips: [TripRecord], chosen: Place?) -> Place? {
        isStartSelectable(trips: trips) ? chosen : currentPlace(trips: trips)
    }
}
