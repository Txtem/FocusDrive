import ActivityKit
import Foundation

/// Startet, aktualisiert und beendet die Live Activity der laufenden Fahrt.
/// Lokal, ohne Push: Countdown und Fortschritt zeichnet das System aus den Zeitstempeln.
@MainActor
enum LiveActivities {
    typealias State = DriveActivityAttributes.ContentState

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
        let state = State(phase: .driving, abortAt: nil)
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: content(state, arrival: attributes.arrival),
                pushType: nil
            )
        } catch {
            print("FocusDrive: Live Activity nicht gestartet: \(error)")
        }
    }

    /// App verlassen: Live Activity warnt mit Countdown bis zum Abbruch.
    static func showAway(tripID: UUID, abortAt: Date?) {
        update(tripID: tripID, state: State(phase: .away, abortAt: abortAt))
    }

    /// Zurück in der App oder Sperren bestätigt: normale Anzeige.
    static func showDriving(tripID: UUID) {
        update(tripID: tripID, state: State(phase: .driving, abortAt: nil))
    }

    /// Fahrt beendet. Ist die App offen, verschwindet die Activity sofort (die App zeigt das Ergebnis),
    /// sonst bleibt das Ergebnis eine Weile auf dem Sperrbildschirm.
    static func end(tripID: UUID, arrived: Bool, appIsActive: Bool) {
        let state = State(phase: arrived ? .arrived : .aborted, abortAt: nil)
        for activity in Activity<DriveActivityAttributes>.activities where activity.attributes.tripID == tripID {
            let final = ActivityContent(state: state, staleDate: nil)
            let policy: ActivityUIDismissalPolicy = appIsActive
                ? .immediate
                : .after(.now.addingTimeInterval(30 * 60))
            Task { await activity.end(final, dismissalPolicy: policy) }
        }
    }

    /// Räumt Activities auf, die zu keiner laufenden Fahrt mehr gehören (z. B. nach einem Neustart).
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
        if exists {
            showDriving(tripID: trip.id)
        } else {
            start(for: trip)
        }
    }

    private static func update(tripID: UUID, state: State) {
        for activity in Activity<DriveActivityAttributes>.activities where activity.attributes.tripID == tripID {
            let content = content(state, arrival: activity.attributes.arrival)
            Task { await activity.update(content) }
        }
    }

    private static func content(_ state: State, arrival: Date) -> ActivityContent<State> {
        ActivityContent(
            state: state,
            staleDate: DriveActivityDisplay.staleDate(state: state, arrival: arrival)
        )
    }
}
