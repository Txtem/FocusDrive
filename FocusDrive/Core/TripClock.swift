import Foundation

/// Alles, was die Fahrt anzeigt, berechnet aus gespeicherten Zeitstempeln. Kein hochzählender Timer:
/// Nach Sperren oder App-Neustart ergibt dieselbe Uhrzeit dasselbe Ergebnis.
struct TripClock: Equatable {
    var startedAt: Date
    /// Erwartete Fahrzeit der Route (Fokuszeit).
    var plannedDuration: TimeInterval
    /// 1 normal, 60 im Debug-Zeitraffer.
    var timeScale: Double
    /// Streckenlänge laut Routenberechnung.
    var distance: Double

    /// Tatsächliche Dauer auf der Uhr.
    var effectiveDuration: TimeInterval {
        plannedDuration / max(timeScale, 1)
    }

    var plannedArrival: Date {
        startedAt.addingTimeInterval(effectiveDuration)
    }

    /// Anteil der vergangenen Zeit, 0…1.
    func fraction(at now: Date) -> Double {
        guard effectiveDuration > 0 else { return 1 }
        return min(max(now.timeIntervalSince(startedAt) / effectiveDuration, 0), 1)
    }

    func remainingTime(at now: Date) -> TimeInterval {
        max(0, plannedArrival.timeIntervalSince(now))
    }

    func remainingDistance(at now: Date) -> Double {
        distance * (1 - fraction(at: now))
    }

    func hasArrived(at now: Date) -> Bool {
        now >= plannedArrival
    }
}
