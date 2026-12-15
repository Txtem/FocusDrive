import Foundation
import Observation
import SwiftData
import UIKit

/// Ergebnis einer beendeten Fahrt für den Abschluss-Bildschirm.
struct FinishedTrip: Identifiable, Equatable {
    let id: UUID
    let arrived: Bool
    let start: String
    let destination: String
    let distance: Double
    let focusTime: TimeInterval
    let task: String?
}

/// Startet und beendet Fahrten. Eine Fahrt endet nur durch Ankunft oder Abbruch von Hand:
/// Sperren, App-Wechsel und Schließen der App haben keinen Einfluss, es zählen die Zeitstempel.
@MainActor
@Observable
final class TripCoordinator {
    var finished: FinishedTrip?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(context: ModelContext) {
        self.context = context
        observeReturn()
        refresh()
        LiveActivities.sync(activeTrip: activeTrip())
    }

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
        finish(trip, status: .aborted, at: .now)
    }

    /// Prüft anhand der Zeitstempel, ob die laufende Fahrt angekommen ist.
    func refresh(now: Date = .now) {
        guard let trip = activeTrip(), trip.clock.hasArrived(at: now) else { return }
        finish(trip, status: .arrived, at: trip.clock.plannedArrival)
    }

    private func finish(_ trip: Trip, status: TripStatus, at date: Date) {
        trip.status = status
        trip.endedAt = date
        save()
        if status == .aborted {
            Notifications.cancelArrival(tripID: trip.id)
        }
        LiveActivities.endAll(except: nil)
        finished = FinishedTrip(
            id: trip.id,
            arrived: status == .arrived,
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

    /// Beim Zurückkommen sofort prüfen, ob die Fahrt inzwischen angekommen ist.
    private func observeReturn() {
        for name in [UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification] {
            let token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            observers.append(token)
        }
    }
}
