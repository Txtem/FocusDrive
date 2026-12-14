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
}

enum TripOutcome: Equatable {
    case driving
    case arrived(at: Date)
    case aborted(at: Date)
}

/// Entscheidet, ob eine laufende Fahrt angekommen oder abgebrochen ist.
/// Was zuerst eintritt, gewinnt: geplante Ankunft oder "App verlassen + 30 s".
enum TripResolver {
    static let grace: TimeInterval = 30

    static func resolve(clock: TripClock, leftAppAt: Date?, leftByLocking: Bool, now: Date) -> TripOutcome {
        let arrival = clock.plannedArrival
        if let leftAppAt, !leftByLocking {
            let abortAt = leftAppAt.addingTimeInterval(grace)
            if abortAt < arrival && now >= abortAt {
                return .aborted(at: abortAt)
            }
        }
        if now >= arrival {
            return .arrived(at: arrival)
        }
        return .driving
    }
}

enum AwayDecision: Equatable {
    /// iOS meldet: geschützte Daten sind gesperrt. Sicher gesperrt.
    case locked
    /// Wirkt wie Sperren, Bestätigung durch iOS steht noch aus.
    case probablyLocked
    /// Wirkt wie Wechsel in eine andere App.
    case switchedApp
}

/// Regeln, um Sperren und App-Wechsel zu unterscheiden. iOS liefert dafür kein eindeutiges Signal,
/// siehe README. Hier steckt nur die Entscheidungslogik, damit sie testbar ist.
enum AwayPolicy {
    /// Beim Sperren folgen "inaktiv" und "Hintergrund" fast sofort aufeinander.
    static let quickTransition: TimeInterval = 0.25
    /// So lange wartet die Warnung, wenn es nach Sperren aussieht (iOS bestätigt nach ca. 10 s).
    static let lockConfirmationWindow: TimeInterval = 12
    /// Kommt die Sperr-Meldung später, war es vermutlich ein App-Wechsel mit späterem Sperren.
    static let lockSignalDeadline: TimeInterval = 15

    static func decide(protectedDataAvailable: Bool, hasPasscode: Bool, quickTransition: Bool) -> AwayDecision {
        if !protectedDataAvailable { return .locked }
        if !hasPasscode {
            // Ohne Gerätecode kommt nie eine Bestätigung: nur die Zeit-Heuristik zählt.
            return quickTransition ? .locked : .switchedApp
        }
        return quickTransition ? .probablyLocked : .switchedApp
    }

    static func acceptsLockSignal(leftAt: Date, signalAt: Date) -> Bool {
        signalAt.timeIntervalSince(leftAt) <= lockSignalDeadline
    }
}
