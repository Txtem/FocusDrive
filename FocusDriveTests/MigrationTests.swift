import SwiftData
import XCTest
@testable import FocusDrive

/// Datenbank der ersten Version, noch mit den Feldern der abgeschafften 30-Sekunden-Regel.
enum FirstVersion {
    @Model
    final class Trip {
        var id: UUID = UUID()
        var statusRaw: String = "driving"
        var startedAt: Date = Date()
        var plannedDuration: TimeInterval = 0
        var timeScale: Double = 1
        var endedAt: Date?
        var task: String?
        var distance: Double = 0
        var startName: String = ""
        var startLatitude: Double = 0
        var startLongitude: Double = 0
        var destinationName: String = ""
        var destinationLatitude: Double = 0
        var destinationLongitude: Double = 0
        @Attribute(.externalStorage) var routeData: Data = Data()
        var leftAppAt: Date?
        var leftByLocking: Bool = false

        init() {}
    }
}

@MainActor
final class MigrationTests: XCTestCase {
    func testTripsOfTheFirstVersionSurviveTheUpdate() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("test.store")
        let route = RouteCoding.encode([Coordinate(latitude: 52, longitude: 10), Coordinate(latitude: 53, longitude: 10)])

        try autoreleasepool {
            let container = try ModelContainer(for: FirstVersion.Trip.self, configurations: ModelConfiguration(url: url))
            let old = FirstVersion.Trip()
            old.statusRaw = "arrived"
            old.destinationName = "Hamburg"
            old.distance = 282_000
            old.routeData = route
            old.leftAppAt = Date()
            let context = ModelContext(container)
            context.insert(old)
            try context.save()
        }

        let container = try ModelContainer(for: FocusDrive.Trip.self, configurations: ModelConfiguration(url: url))
        let trips = try ModelContext(container).fetch(FetchDescriptor<FocusDrive.Trip>())
        XCTAssertEqual(trips.count, 1)
        XCTAssertEqual(trips.first?.status, .arrived)
        XCTAssertEqual(trips.first?.destinationName, "Hamburg")
        XCTAssertEqual(trips.first?.distance, 282_000)
        XCTAssertEqual(trips.first?.routeCoordinates.count, 2)
    }
}
