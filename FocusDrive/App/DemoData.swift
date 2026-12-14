#if DEBUG
import Foundation
import SwiftData

/// Beispielfahrten für UI-Tests und Screenshots. Nur in Debug-Builds.
/// Die Routen werden echt über MKDirections berechnet; es gibt keine erfundenen Linien.
enum DemoData {
    private struct Leg {
        let from: Place
        let to: Place
        let daysAgo: Int
        let hour: Int
        let aborted: Bool
        let task: String?
    }

    @MainActor
    static func seedIfEmpty(into context: ModelContext) async {
        let existing = (try? context.fetchCount(FetchDescriptor<Trip>())) ?? 0
        guard existing == 0 else { return }

        let berlin = Place(name: "Berlin", latitude: 52.5251, longitude: 13.3694)
        let hamburg = Place(name: "Hamburg", latitude: 53.5530, longitude: 10.0069)
        let bremen = Place(name: "Bremen", latitude: 53.0831, longitude: 8.8135)
        let hannover = Place(name: "Hannover", latitude: 52.3765, longitude: 9.7410)
        let goettingen = Place(name: "Göttingen", latitude: 51.5365, longitude: 9.9269)
        let kassel = Place(name: "Kassel", latitude: 51.3130, longitude: 9.4467)
        let fulda = Place(name: "Fulda", latitude: 50.5546, longitude: 9.6840)

        // Ankunftstage: -9, -6, -5, -4, -1, heute → aktuelle Serie 2, längste 3. Ein Abbruch.
        let legs = [
            Leg(from: berlin, to: hamburg, daysAgo: 9, hour: 18, aborted: false, task: "Statistik-Klausur vorbereiten"),
            Leg(from: hamburg, to: bremen, daysAgo: 6, hour: 18, aborted: false, task: "Kapitel 4 lesen"),
            Leg(from: bremen, to: hannover, daysAgo: 5, hour: 10, aborted: true, task: nil),
            Leg(from: bremen, to: hannover, daysAgo: 5, hour: 18, aborted: false, task: "Hausarbeit Gliederung"),
            Leg(from: hannover, to: goettingen, daysAgo: 4, hour: 18, aborted: false, task: nil),
            Leg(from: goettingen, to: kassel, daysAgo: 1, hour: 18, aborted: false, task: "Vokabeln"),
            Leg(from: kassel, to: fulda, daysAgo: 0, hour: 0, aborted: false, task: "Folien fertigstellen"),
        ]

        let calendar = Calendar.current
        let now = Date.now
        var trips: [Trip] = []
        for leg in legs {
            guard let route = await route(from: leg.from, to: leg.to) else { continue }
            let end: Date
            if leg.daysAgo == 0 {
                end = now.addingTimeInterval(-60)
            } else {
                let day = calendar.date(byAdding: .day, value: -leg.daysAgo, to: now) ?? now
                end = calendar.date(bySettingHour: leg.hour, minute: 0, second: 0, of: day) ?? day
            }
            let start = end.addingTimeInterval(-route.expectedTravelTime)
            let trip = Trip(start: leg.from, destination: leg.to, route: route, task: leg.task, startedAt: start)
            if leg.aborted {
                trip.status = .aborted
                trip.endedAt = start.addingTimeInterval(route.expectedTravelTime * 0.4)
            } else {
                trip.status = .arrived
                trip.endedAt = end
            }
            trips.append(trip)
        }

        // Erst am Ende einfügen, damit Tests auf den fertigen Zustand warten können.
        for trip in trips {
            context.insert(trip)
        }
        try? context.save()
    }

    private static func route(from: Place, to: Place) async -> PlannedRoute? {
        for attempt in 0..<4 {
            if let route = try? await RouteService.calculate(from: from, to: to) {
                return route
            }
            try? await Task.sleep(nanoseconds: UInt64(2 + attempt * 2) * 1_000_000_000)
        }
        return nil
    }
}
#endif
