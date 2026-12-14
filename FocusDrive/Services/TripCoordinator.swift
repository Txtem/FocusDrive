import Foundation
import Observation
import SwiftData
import UIKit

/// Ergebnis einer beendeten Fahrt für den Abschluss-Bildschirm.
struct FinishedTrip: Identifiable, Equatable {
    enum Kind: Equatable {
        case arrived
        case abortedManually
        case abortedLeftApp
    }

    let id: UUID
    let kind: Kind
    let start: String
    let destination: String
    let distance: Double
    let focusTime: TimeInterval
    let task: String?
}

/// Startet, beendet und überwacht Fahrten. Reagiert auf das Verlassen der App:
/// Sperren ist erlaubt, ein App-Wechsel bricht nach 30 Sekunden ab.
@MainActor
@Observable
final class TripCoordinator {
    var finished: FinishedTrip?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var resignedActiveAt: Date?
    @ObservationIgnored private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(context: ModelContext) {
        self.context = context
        observeLifecycle()
        refresh()
        LiveActivities.sync(activeTrip: activeTrip())
    }

    // MARK: - Fahrt

    func activeTrip() -> Trip? {
        var descriptor = FetchDescriptor<Trip>(
            predicate: #Predicate<Trip> { trip in trip.statusRaw == "driving" },
            sortBy: [SortDescriptor(\Trip.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func start(from start: Place, to destination: Place, route: PlannedRoute, task: String?) {
        guard activeTrip() == nil else { return }
        let trimmed = task?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trip = Trip(
            start: start,
            destination: destination,
            route: route,
            task: trimmed.isEmpty ? nil : trimmed,
            startedAt: .now,
            timeScale: DebugSettings.timeScale
        )
        context.insert(trip)
        save()
        LiveActivities.start(for: trip)

        let id = trip.id
        let name = destination.name
        let arrival = trip.clock.plannedArrival
        Task {
            if !LaunchOptions.isUITesting {
                await Notifications.requestAuthorization()
            }
            Notifications.scheduleArrival(tripID: id, destination: name, at: arrival)
        }
    }

    func abort() {
        guard let trip = activeTrip() else { return }
        finish(trip, status: .aborted, at: .now, kind: .abortedManually)
    }

    /// Prüft anhand der Zeitstempel, ob die laufende Fahrt angekommen oder abgebrochen ist.
    func refresh(now: Date = .now) {
        guard let trip = activeTrip() else { return }
        switch trip.outcome(at: now) {
        case .driving:
            break
        case .arrived(let date):
            finish(trip, status: .arrived, at: date, kind: .arrived)
        case .aborted(let date):
            finish(trip, status: .aborted, at: date, kind: .abortedLeftApp)
        }
    }

    private func finish(_ trip: Trip, status: TripStatus, at date: Date, kind: FinishedTrip.Kind) {
        trip.status = status
        trip.endedAt = date
        trip.leftAppAt = nil
        trip.leftByLocking = false
        save()
        Notifications.cancelAway()
        if status == .aborted {
            Notifications.cancelArrival(tripID: trip.id)
        }
        LiveActivities.end(
            tripID: trip.id,
            arrived: status == .arrived,
            appIsActive: UIApplication.shared.applicationState == .active
        )
        endBackgroundTask()
        finished = FinishedTrip(
            id: trip.id,
            kind: kind,
            start: trip.startName,
            destination: trip.destinationName,
            distance: trip.distance,
            focusTime: status == .arrived
                ? trip.plannedDuration
                : max(0, date.timeIntervalSince(trip.startedAt)) * max(trip.timeScale, 1),
            task: trip.task
        )
    }

    private func save() {
        do {
            try context.save()
        } catch {
            print("FocusDrive: Speichern fehlgeschlagen: \(error)")
        }
    }

    // MARK: - App verlassen

    private func observeLifecycle() {
        let center = NotificationCenter.default
        func on(_ name: Notification.Name, _ handler: @escaping @MainActor (TripCoordinator) -> Void) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if let self { handler(self) }
                }
            }
            observers.append(token)
        }
        on(UIApplication.willResignActiveNotification) { $0.resignedActiveAt = .now }
        on(UIApplication.didEnterBackgroundNotification) { $0.didEnterBackground() }
        on(UIApplication.protectedDataWillBecomeUnavailableNotification) { $0.deviceDidLock() }
        on(UIApplication.willEnterForegroundNotification) { $0.didReturn() }
        on(UIApplication.didBecomeActiveNotification) { $0.didReturn() }
        on(UIApplication.willTerminateNotification) { $0.willTerminate() }
    }

    private func didEnterBackground() {
        refresh()
        guard let trip = activeTrip() else { return }
        let now = Date.now
        let quick = resignedActiveAt.map { now.timeIntervalSince($0) < AwayPolicy.quickTransition } ?? false
        let decision = AwayPolicy.decide(
            protectedDataAvailable: UIApplication.shared.isProtectedDataAvailable,
            hasPasscode: DeviceSecurity.hasPasscode,
            quickTransition: quick
        )
        trip.leftAppAt = now
        trip.leftByLocking = decision == .locked
        save()
        guard decision != .locked else { return }

        // Sieht es nach Sperren aus, wartet die Warnung auf die Bestätigung durch iOS,
        // damit nicht nach jedem Sperren der Sperrbildschirm aufleuchtet.
        let warningAfter = decision == .probablyLocked ? AwayPolicy.lockConfirmationWindow : 1
        let abortAt = now.addingTimeInterval(TripResolver.grace)
        let abortAfter: TimeInterval? = abortAt < trip.clock.plannedArrival ? TripResolver.grace : nil
        Notifications.scheduleAway(warningAfter: warningAfter, abortAfter: abortAfter, start: trip.startName)
        beginBackgroundTask()
        if abortAfter != nil {
            showAwayInLiveActivity(trip: trip, leftAt: now, abortAt: abortAt, after: warningAfter)
        }
    }

    /// Wie die Mitteilung erscheint die Warnung erst nach `delay`: Sieht es nach Sperren aus, wartet sie
    /// auf die Bestätigung durch iOS. Die Hintergrund-Aufgabe hält die App so lange wach.
    private func showAwayInLiveActivity(trip: Trip, leftAt: Date, abortAt: Date, after delay: TimeInterval) {
        let tripID = trip.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self,
                  let current = self.activeTrip(),
                  current.id == tripID,
                  current.leftAppAt == leftAt,
                  !current.leftByLocking else { return }
            LiveActivities.showAway(tripID: tripID, abortAt: abortAt)
        }
    }

    /// iOS meldet: geschützte Daten werden gesperrt (nur mit Gerätecode, ca. 10 s nach dem Sperren).
    private func deviceDidLock() {
        guard let trip = activeTrip(),
              let leftAt = trip.leftAppAt,
              !trip.leftByLocking,
              AwayPolicy.acceptsLockSignal(leftAt: leftAt, signalAt: .now) else { return }
        trip.leftByLocking = true
        save()
        Notifications.cancelAway()
        LiveActivities.showDriving(tripID: trip.id)
        endBackgroundTask()
    }

    private func didReturn() {
        refresh()
        if let trip = activeTrip(), trip.leftAppAt != nil {
            trip.leftAppAt = nil
            trip.leftByLocking = false
            save()
            LiveActivities.showDriving(tripID: trip.id)
        }
        Notifications.cancelAway()
        endBackgroundTask()
        resignedActiveAt = nil
    }

    /// Beenden aus der App-Übersicht zählt wie ein App-Wechsel.
    private func willTerminate() {
        guard let trip = activeTrip(), trip.leftAppAt == nil else { return }
        trip.leftAppAt = .now
        trip.leftByLocking = false
        save()
        LiveActivities.showAway(tripID: trip.id, abortAt: trip.leftAppAt?.addingTimeInterval(TripResolver.grace))
    }

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Sperr-Erkennung") { [weak self] in
            MainActor.assumeIsolated {
                self?.endBackgroundTask()
            }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
