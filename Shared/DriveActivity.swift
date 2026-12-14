import ActivityKit
import Foundation
import SwiftUI

/// Live Activity einer Fahrt: wird von der App gestartet und vom Widget gezeichnet.
/// Alles Zeitabhängige zeichnet das System selbst (Timer-Text, Fortschrittsbalken),
/// deshalb braucht es weder Push noch eine App Group.
struct DriveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable {
            case driving
            /// App verlassen, Abbruch droht.
            case away
            case arrived
            case aborted
        }

        var phase: Phase
        /// Bei `away`: Zeitpunkt, zu dem die Fahrt abgebrochen wird.
        var abortAt: Date?
    }

    var tripID: UUID
    var start: String
    var destination: String
    var task: String?
    /// Streckenlänge in Metern.
    var distance: Double
    var startedAt: Date
    /// Geplante Ankunft auf der Uhr (im Debug-Zeitraffer entsprechend früher).
    var arrival: Date

    var timerRange: ClosedRange<Date> {
        startedAt...max(arrival, startedAt.addingTimeInterval(1))
    }
}

/// Was die Live Activity gerade zeigt.
enum DriveActivityDisplay: Equatable {
    case driving
    case away(abortAt: Date)
    case arrived
    case aborted

    /// Die App ist im Hintergrund oft schon eingefroren, wenn die Fahrt endet. Deshalb läuft der Inhalt
    /// mit einem Ablaufdatum (staleDate): Bei Ankunft oder Abbruchzeitpunkt wird er "stale",
    /// und das Widget zeigt dann das Ergebnis, das zu diesem Zeitpunkt feststeht.
    static func resolve(
        state: DriveActivityAttributes.ContentState,
        arrival: Date,
        isStale: Bool
    ) -> DriveActivityDisplay {
        switch state.phase {
        case .arrived:
            return .arrived
        case .aborted:
            return .aborted
        case .driving:
            return isStale ? .arrived : .driving
        case .away:
            guard let abortAt = state.abortAt, abortAt < arrival else {
                return isStale ? .arrived : .driving
            }
            return isStale ? .aborted : .away(abortAt: abortAt)
        }
    }

    /// Ab wann der Inhalt als abgelaufen gilt.
    static func staleDate(state: DriveActivityAttributes.ContentState, arrival: Date) -> Date {
        if state.phase == .away, let abortAt = state.abortAt, abortAt < arrival {
            return abortAt
        }
        return arrival
    }
}

/// Farben, die App und Widget gemeinsam nutzen.
enum Palette {
    /// Bernstein: Route, Ziel, Hauptaktionen.
    static let route = Color(red: 1.0, green: 0.69, blue: 0.125)
    /// Mintgrün: Start und aktueller Standort.
    static let start = Color(red: 0.30, green: 0.85, blue: 0.62)
    static let warning = Color(red: 1.0, green: 0.45, blue: 0.35)
}
