import ActivityKit
import Foundation
import SwiftUI

/// Live Activity einer Fahrt: wird von der App gestartet und vom Widget gezeichnet.
/// Alles Zeitabhängige zeichnet das System selbst (Timer-Text, Fortschrittsbalken),
/// deshalb braucht es weder Push noch eine App Group.
struct DriveActivityAttributes: ActivityAttributes {
    /// Während der Fahrt ändert sich nichts: Alles folgt aus Start- und Ankunftszeit.
    struct ContentState: Codable, Hashable {}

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

/// Farben, die App und Widget gemeinsam nutzen.
enum Palette {
    /// Bernstein: Route, Ziel, Hauptaktionen.
    static let route = Color(red: 1.0, green: 0.69, blue: 0.125)
    /// Mintgrün: Start und aktueller Standort.
    static let start = Color(red: 0.30, green: 0.85, blue: 0.62)
    static let warning = Color(red: 1.0, green: 0.45, blue: 0.35)
}
