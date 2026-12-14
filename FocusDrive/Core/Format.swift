import Foundation

/// Deutsche Anzeigeformate für Strecke, Dauer und Uhrzeit.
enum Format {
    static let locale = Locale(identifier: "de_DE")

    /// "650 m", "8,4 km", "286 km", "1.234 km"
    static func distance(_ meters: Double) -> String {
        let meters = max(0, meters)
        if meters < 1000 {
            let rounded = Int((meters / 10).rounded()) * 10
            return "\(rounded) m"
        }
        let km = meters / 1000
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        let digits = km < 10 ? 1 : 0
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        let number = formatter.string(from: NSNumber(value: km)) ?? String(Int(km))
        return "\(number) km"
    }

    /// "45 Min.", "1 Std.", "2 Std. 51 Min.", "< 1 Min."
    static func duration(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int((max(0, seconds) / 60).rounded())
        if totalMinutes < 1 { return "< 1 Min." }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 { return "\(minutes) Min." }
        if minutes == 0 { return "\(hours) Std." }
        return "\(hours) Std. \(minutes) Min."
    }

    /// "17:42"
    static func clock(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
