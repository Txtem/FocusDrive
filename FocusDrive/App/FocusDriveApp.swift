import SwiftData
import SwiftUI

@main
struct FocusDriveApp: App {
    private let container: ModelContainer

    init() {
        // SwiftData legt den Ordner zwar selbst an, protokolliert beim ersten Start aber Fehler, wenn er fehlt.
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: LaunchOptions.isUITesting)
        do {
            container = try ModelContainer(for: Trip.self, configurations: configuration)
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Theme.route)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    var body: some View {
        PlannerView()
    }
}

/// Startoptionen nur für Tests (in Release-Builds immer aus).
enum LaunchOptions {
    static var isUITesting: Bool { flag("-uiTesting") }
    /// Setzt Berlin → Hamburg vor, damit UI-Tests die Routenvorschau prüfen können.
    static var demoRoute: Bool { flag("-demoRoute") }

    private static func flag(_ name: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(name)
        #else
        return false
        #endif
    }
}
