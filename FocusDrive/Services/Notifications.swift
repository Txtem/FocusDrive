import Foundation
import LocalAuthentication
import UserNotifications

/// Lokale Mitteilungen: Ankunft, Warnung beim Verlassen der App, Abbruch.
enum Notifications {
    static let warningID = "away-warning"
    static let abortID = "away-abort"

    private static var center: UNUserNotificationCenter { .current() }

    static func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    static func scheduleArrival(tripID: UUID, destination: String, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = "Angekommen in \(destination)"
        content.body = "Deine Fokusfahrt ist geschafft. \(destination) ist jetzt dein Standort."
        content.sound = .default
        add(id: arrivalID(tripID), content: content, after: date.timeIntervalSinceNow)
    }

    static func cancelArrival(tripID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [arrivalID(tripID)])
    }

    /// Warnung nach `warningAfter` Sekunden, Abbruch-Mitteilung nach `abortAfter` (falls die Fahrt
    /// bis dahin nicht ohnehin angekommen ist).
    static func scheduleAway(warningAfter: TimeInterval, abortAfter: TimeInterval?, start: String) {
        let secondsLeft = Int((TripResolver.grace - warningAfter).rounded())
        let warning = UNMutableNotificationContent()
        warning.title = "Zurück zur Fahrt!"
        warning.body = "Du hast FocusDrive verlassen. Komm in \(secondsLeft) Sekunden zurück, sonst wird die Fahrt abgebrochen."
        warning.sound = .default
        add(id: warningID, content: warning, after: warningAfter)

        if let abortAfter {
            let abort = UNMutableNotificationContent()
            abort.title = "Fahrt abgebrochen"
            abort.body = "Du warst länger als 30 Sekunden weg. Du bleibst in \(start)."
            abort.sound = .default
            add(id: abortID, content: abort, after: abortAfter)
        }
    }

    static func cancelAway() {
        center.removePendingNotificationRequests(withIdentifiers: [warningID, abortID])
        center.removeDeliveredNotifications(withIdentifiers: [warningID])
    }

    private static func arrivalID(_ tripID: UUID) -> String {
        "arrival-\(tripID.uuidString)"
    }

    private static func add(id: String, content: UNNotificationContent, after interval: TimeInterval) {
        guard interval > 0 else { return }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, interval), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
    }
}

enum DeviceSecurity {
    /// Ist ein Gerätecode gesetzt? Nur dann meldet iOS das Sperren über den Datenschutz.
    static var hasPasscode: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }
}

enum DebugSettings {
    static let timeLapseKey = "debugTimeLapse"

    /// Zeitfaktor für neue Fahrten. In Release-Builds immer 1.
    static var timeScale: Double {
        #if DEBUG
        if let override = LaunchOptions.timeScaleOverride { return override }
        return UserDefaults.standard.bool(forKey: timeLapseKey) ? 60 : 1
        #else
        return 1
        #endif
    }
}
