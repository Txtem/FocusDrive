import Foundation

/// Serien aufeinanderfolgender Tage mit mindestens einer Ankunft.
/// Ein Tag zählt nach dem Kalendertag der Ankunft (nicht des Starts).
enum Streaks {
    static func activeDays(_ dates: [Date], calendar: Calendar) -> Set<Date> {
        Set(dates.map { calendar.startOfDay(for: $0) })
    }

    /// Aktuelle Serie. Sie reißt erst, wenn ein ganzer Tag ohne Ankunft vorbei ist:
    /// Ist heute noch nichts angekommen, zählt die Serie bis gestern.
    static func current(activeDays: Set<Date>, today: Date, calendar: Calendar) -> Int {
        let todayStart = calendar.startOfDay(for: today)
        var day: Date
        if activeDays.contains(todayStart) {
            day = todayStart
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart), activeDays.contains(yesterday) {
            day = yesterday
        } else {
            return 0
        }
        var count = 0
        while activeDays.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    static func longest(activeDays: Set<Date>, calendar: Calendar) -> Int {
        let sorted = activeDays.sorted()
        var best = 0
        var run = 0
        var previous: Date?
        for day in sorted {
            if let previous, calendar.date(byAdding: .day, value: 1, to: previous) == day {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }
}

enum StatsPeriod: String, CaseIterable, Identifiable {
    case day
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return "Tag"
        case .week: return "Woche"
        case .month: return "Monat"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        }
    }

    /// Wie viele Zeiträume das Diagramm zeigt.
    var bucketCount: Int {
        switch self {
        case .day: return 14
        case .week: return 12
        case .month: return 12
        }
    }
}

struct FocusBucket: Identifiable, Equatable {
    let start: Date
    let seconds: TimeInterval
    var id: Date { start }
}

struct StatsSummary: Equatable {
    var totalFocus: TimeInterval = 0
    var totalDistance: Double = 0
    var arrivedCount = 0
    var abortedCount = 0
    var placesVisited = 0
    var currentStreak = 0
    var longestStreak = 0
    var longestTrip: TripRecord?

    /// Abgebrochene Fahrten im Verhältnis zu allen beendeten. nil, solange es keine gibt.
    var abortRate: Double? {
        let finished = arrivedCount + abortedCount
        return finished > 0 ? Double(abortedCount) / Double(finished) : nil
    }
}

/// Statistik aus der Fahrthistorie. Fokuszeit, Kilometer, Streaks und längste Fahrt zählen nur
/// angekommene Fahrten; abgebrochene gehen nur in die Abbruchquote ein.
enum Stats {
    /// Orte näher als dieser Abstand gelten als derselbe Ort.
    static let samePlaceRadius: Double = 1_000

    static func summary(trips: [TripRecord], now: Date, calendar: Calendar) -> StatsSummary {
        let arrived = trips.filter { $0.status == .arrived }
        let days = Streaks.activeDays(arrived.map { $0.endedAt ?? $0.startedAt }, calendar: calendar)
        var summary = StatsSummary()
        summary.totalFocus = arrived.reduce(0) { $0 + $1.plannedDuration }
        summary.totalDistance = arrived.reduce(0) { $0 + $1.distance }
        summary.arrivedCount = arrived.count
        summary.abortedCount = trips.filter { $0.status == .aborted }.count
        summary.placesVisited = visitedPlaces(trips: trips).count
        summary.currentStreak = Streaks.current(activeDays: days, today: now, calendar: calendar)
        summary.longestStreak = Streaks.longest(activeDays: days, calendar: calendar)
        summary.longestTrip = arrived.max { $0.plannedDuration < $1.plannedDuration }
        return summary
    }

    /// Startort der allerersten Fahrt plus alle erreichten Ziele, ohne Doppelte.
    static func visitedPlaces(trips: [TripRecord]) -> [Place] {
        var candidates: [Place] = []
        if let origin = trips.min(by: { $0.startedAt < $1.startedAt })?.start {
            candidates.append(origin)
        }
        candidates += trips
            .filter { $0.status == .arrived }
            .sorted { ($0.endedAt ?? $0.startedAt) < ($1.endedAt ?? $1.startedAt) }
            .map(\.destination)

        var unique: [Place] = []
        for place in candidates where !unique.contains(where: { Geo.distance($0.coordinate, place.coordinate) < samePlaceRadius }) {
            unique.append(place)
        }
        return unique
    }

    /// Fokuszeit je Tag, Woche oder Monat für die letzten Zeiträume bis einschließlich dem aktuellen.
    static func focusBuckets(trips: [TripRecord], period: StatsPeriod, now: Date, calendar: Calendar) -> [FocusBucket] {
        guard let current = calendar.dateInterval(of: period.component, for: now) else { return [] }
        let arrived = trips.filter { $0.status == .arrived }
        var buckets: [FocusBucket] = []
        for offset in stride(from: period.bucketCount - 1, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: period.component, value: -offset, to: current.start),
                  let interval = calendar.dateInterval(of: period.component, for: start) else { continue }
            let seconds = arrived
                .filter { interval.contains($0.endedAt ?? $0.startedAt) && ($0.endedAt ?? $0.startedAt) < interval.end }
                .reduce(0) { $0 + $1.plannedDuration }
            buckets.append(FocusBucket(start: interval.start, seconds: seconds))
        }
        return buckets
    }
}

enum ScreenGeometry {
    /// Abstand eines Punkts zu einer Strecke in Bildschirmpunkten (für das Antippen von Routen).
    static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }
}

enum PolylineSimplifier {
    /// Douglas-Peucker: entfernt Punkte, die weniger als `tolerance` Meter von der Linie abweichen.
    /// Nur zum Zeichnen der Gesamtkarte; gespeichert bleibt immer die volle Route.
    static func simplify(_ points: [Coordinate], tolerance: Double) -> [Coordinate] {
        guard points.count > 2 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var stack: [(Int, Int)] = [(0, points.count - 1)]
        while let range = stack.popLast() {
            let (first, last) = range
            guard last > first + 1 else { continue }
            var maxDistance = 0.0
            var index = first
            for i in (first + 1)..<last {
                let d = perpendicularDistance(points[i], points[first], points[last])
                if d > maxDistance {
                    maxDistance = d
                    index = i
                }
            }
            if maxDistance > tolerance {
                keep[index] = true
                stack.append((first, index))
                stack.append((index, last))
            }
        }
        return points.indices.filter { keep[$0] }.map { points[$0] }
    }

    /// Näherung in einer lokalen Ebene (Meter), genau genug für kurze Polyline-Abschnitte.
    private static func perpendicularDistance(_ p: Coordinate, _ a: Coordinate, _ b: Coordinate) -> Double {
        let metersPerDegree = 111_320.0
        let cosLat = cos(a.latitude * .pi / 180)
        func project(_ c: Coordinate) -> CGPoint {
            CGPoint(x: (c.longitude - a.longitude) * metersPerDegree * cosLat, y: (c.latitude - a.latitude) * metersPerDegree)
        }
        return Double(ScreenGeometry.distance(from: project(p), toSegment: project(a), project(b)))
    }
}
