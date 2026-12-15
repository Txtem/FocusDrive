import ActivityKit
import Foundation

/// Startet und beendet die Live Activity der laufenden Fahrt.
/// Lokal, ohne Push: Countdown und Fortschritt zeichnet das System aus den Zeitstempeln.
@MainActor
enum LiveActivities {
    static func start(for trip: Trip) {
        endAll(except: nil)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = DriveActivityAttributes(
            tripID: trip.id,
            start: trip.startName,
            destination: trip.destinationName,
            task: trip.task,
            distance: trip.distance,
            startedAt: trip.startedAt,
            arrival: trip.clock.plannedArrival
        )
        do {
            // Zur Ankunftszeit läuft der Inhalt ab, dann zeigt das Widget "Angekommen",
            // auch wenn die App nicht läuft.
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: DriveActivityAttributes.ContentState(), staleDate: attributes.arrival),
                pushType: nil
            )
        } catch {
            print("FocusDrive: Live Activity nicht gestartet: \(error)")
        }
    }

    /// Beendet alle Activities außer der von `tripID`.
    static func endAll(except tripID: UUID?) {
        for activity in Activity<DriveActivityAttributes>.activities where activity.attributes.tripID != tripID {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Nach dem Start der App: Activity passend zur laufenden Fahrt herstellen.
    static func sync(activeTrip: Trip?) {
        endAll(except: activeTrip?.id)
        guard let trip = activeTrip else { return }
        let exists = Activity<DriveActivityAttributes>.activities.contains { $0.attributes.tripID == trip.id }
        if !exists {
            start(for: trip)
        }
    }
}
