import SwiftData
import SwiftUI

@main
struct FocusDriveApp: App {
    private let container: ModelContainer
    @State private var coordinator: TripCoordinator

    init() {
        // SwiftData legt den Ordner zwar selbst an, protokolliert beim ersten Start aber Fehler, wenn er fehlt.
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        }
        let configuration = ModelConfiguration(isStoredInMemoryOnly: LaunchOptions.isUITesting)
        let container: ModelContainer
        do {
            container = try ModelContainer(for: Trip.self, configurations: configuration)
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }
        self.container = container
        _coordinator = State(initialValue: TripCoordinator(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Theme.route)
        }
        .modelContainer(container)
        .environment(coordinator)
    }
}

struct RootView: View {
    @Environment(TripCoordinator.self) private var coordinator
    @Query(
        filter: #Predicate<Trip> { trip in trip.statusRaw == "driving" },
        sort: \Trip.startedAt,
        order: .reverse
    ) private var activeTrips: [Trip]

    @Environment(\.modelContext) private var modelContext
    @State private var tab: AppTab = .drive

    enum AppTab: Hashable {
        case drive
        case map
        case stats
    }

    var body: some View {
        @Bindable var bindable = coordinator
        Group {
            if let trip = activeTrips.first {
                // Während der Fahrt gibt es nur die Fahrt, keine Tabs.
                DriveView(trip: trip)
                    .id(trip.id)
            } else {
                TabView(selection: $tab) {
                    PlannerView()
                        .tabItem { Label("Fahren", systemImage: "car.fill") }
                        .tag(AppTab.drive)
                    OverviewMapView()
                        .tabItem { Label("Karte", systemImage: "map.fill") }
                        .tag(AppTab.map)
                    StatsView()
                        .tabItem { Label("Statistik", systemImage: "chart.bar.fill") }
                        .tag(AppTab.stats)
                }
            }
        }
        .sheet(item: $bindable.finished) { result in
            TripResultView(result: result) {
                coordinator.finished = nil
            }
        }
        .task {
            #if DEBUG
            if LaunchOptions.seedDemoTrips {
                await DemoData.seedIfEmpty(into: modelContext)
            }
            #endif
        }
    }
}

/// Startoptionen nur für Tests (in Release-Builds immer aus).
enum LaunchOptions {
    static var isUITesting: Bool { flag("-uiTesting") }
    /// Setzt Berlin → Hamburg vor, damit UI-Tests die Routenvorschau prüfen können.
    static var demoRoute: Bool { flag("-demoRoute") }
    /// Legt Beispielfahrten mit echten, per MKDirections berechneten Routen an (für Karte und Statistik).
    static var seedDemoTrips: Bool { flag("-seedDemoTrips") }

    /// `-timeScale 900`: beschleunigt Fahrten in UI-Tests.
    static var timeScaleOverride: Double? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-timeScale"), index + 1 < arguments.count else { return nil }
        return Double(arguments[index + 1])
        #else
        return nil
        #endif
    }

    private static func flag(_ name: String) -> Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(name)
        #else
        return false
        #endif
    }
}
