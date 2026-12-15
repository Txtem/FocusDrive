import Foundation
import UserNotifications

/// Lokale Mitteilung bei der Ankunft. Sie wird beim Losfahren geplant und kommt auch,
/// wenn das iPhone gesperrt oder die App geschlossen ist.
enum Notifications {
    private static var center: UNUserNotificationCenter { .current() }

    static func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    static func scheduleArrival(tripID: UUID, destination: String, at date: Date) {
        let interval = date.timeIntervalSinceNow
        guard interval > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Angekommen in \(destination)"
        content.body = "Deine Fokusfahrt ist geschafft. \(destination) ist jetzt dein Standort."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, interval), repeats: false)
        center.add(UNNotificationRequest(identifier: arrivalID(tripID), content: content, trigger: trigger)) { _ in }
    }

    static func cancelArrival(tripID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [arrivalID(tripID)])
    }

    private static func arrivalID(_ tripID: UUID) -> String {
        "arrival-\(tripID.uuidString)"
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
