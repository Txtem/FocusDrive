import XCTest
@testable import FocusDrive

final class CountryTests: XCTestCase {
    private let atlas = CountryAtlas.shared

    private func c(_ lat: Double, _ lon: Double) -> Coordinate {
        Coordinate(latitude: lat, longitude: lon)
    }

    /// Luftlinie mit Zwischenpunkten, nur als Testeingabe.
    private func line(_ points: Coordinate...) -> [Coordinate] {
        var result: [Coordinate] = []
        for (a, b) in zip(points, points.dropFirst()) {
            for i in 0..<200 {
                let t = Double(i) / 200
                result.append(c(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t))
            }
        }
        return result + [points[points.count - 1]]
    }

    func testAtlasIsComplete() {
        XCTAssertGreaterThan(atlas.countries.count, 200)
        XCTAssertEqual(Set(atlas.countries.map(\.code)).count, atlas.countries.count)
        XCTAssertTrue(atlas.countries.allSatisfy { !$0.name.isEmpty && !$0.polygons.isEmpty })
        XCTAssertEqual(atlas["DE"]?.name, "Deutschland")
        XCTAssertEqual(atlas["DE"]?.flag, "🇩🇪")
    }

    func testFindsCountryOfAPlace() {
        let places: [(Coordinate, String)] = [
            (c(52.52, 13.37), "DE"), (c(48.5734, 7.7521), "FR"), (c(47.5596, 7.5886), "CH"),
            (c(47.8095, 13.0550), "AT"), (c(51.1500, 15.0150), "PL"), (c(43.7384, 7.4246), "MC"),
            (c(59.91, 10.75), "NO"), (c(40.71, -74.0), "US"), (c(-33.87, 151.2), "AU"), (c(-29.31, 27.5), "LS"),
        ]
        for (place, code) in places {
            XCTAssertEqual(atlas.country(at: place)?.code, code)
        }
        XCTAssertNil(atlas.country(at: c(45, -35)), "Mitten im Atlantik")
    }

    func testDistanceIsSplitAtTheBorder() {
        // München → Innsbruck.
        let route = line(c(48.137, 11.575), c(47.269, 11.404))
        let distances = atlas.distances(along: route)
        XCTAssertEqual(Set(distances.keys), ["DE", "AT"])
        XCTAssertEqual(distances.values.reduce(0, +), RouteGeometry(route).length, accuracy: 1)
        XCTAssertGreaterThan(distances["DE"] ?? 0, 50_000)
        XCTAssertGreaterThan(distances["AT"] ?? 0, 15_000)
    }

    func testShortHopOverTheBorderDoesNotCount() {
        // Von Kehl kurz über die Grenze und zurück nach Offenburg: kein Frankreich-Besuch.
        let distances = atlas.distances(along: line(c(48.56, 7.86), c(48.573, 7.797), c(48.47, 7.94)))
        XCTAssertEqual(Set(distances.keys), ["DE"])
    }

    func testTinyCountriesCountEvenOnAShortVisit() {
        // Nizza → Monaco.
        let distances = atlas.distances(along: line(c(43.72, 7.29), c(43.7384, 7.4246)))
        XCTAssertNotNil(distances["MC"])
        XCTAssertNotNil(distances["FR"])
    }

    func testLevels() {
        XCTAssertNil(CountryProgress(distance: nil).level)
        XCTAssertEqual(CountryProgress(distance: 3_000).level, .visited)
        XCTAssertEqual(CountryProgress(distance: 499_999).level, .visited)
        XCTAssertEqual(CountryProgress(distance: 500_000).level, .explorer)
        XCTAssertEqual(CountryProgress(distance: 2_000_000).level, .expert)

        let progress = CountryProgress(distance: 1_250_000)
        XCTAssertEqual(progress.fill(of: .visited), 1)
        XCTAssertEqual(progress.fill(of: .explorer), 1)
        XCTAssertEqual(progress.fill(of: .expert), 0.5, accuracy: 1e-9)
        XCTAssertEqual(progress.nextLevel, .expert)
        XCTAssertNil(CountryProgress(distance: 5_000_000).nextLevel)
        XCTAssertEqual(CountryProgress(distance: nil).fill(of: .visited), 0)
    }
}
