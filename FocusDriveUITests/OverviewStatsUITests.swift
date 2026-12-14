import XCTest

/// Gesamtkarte und Statistik mit Beispielfahrten (echte Routen, im Debug-Build angelegt).
final class OverviewStatsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testOverviewMapAndStatistics() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-seedDemoTrips", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        // Fertig angelegt, wenn der Standort Fulda ist (Ziel der letzten Beispielfahrt).
        let startName = app.staticTexts["startName"]
        expectation(for: NSPredicate(format: "label == 'Fulda'"), evaluatedWith: startName)
        waitForExpectations(timeout: 180)
        pause(2)
        snapshot("20-fahren-nach-beispielfahrten", app)

        app.tabBars.buttons["Karte"].tap()
        XCTAssertTrue(app.staticTexts["overviewSummary"].waitForExistence(timeout: 10))
        pause(4)
        snapshot("21-gesamtkarte", app)

        app.buttons["tripListButton"].tap()
        let row = app.buttons["tripRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        snapshot("22-fahrtenliste", app)
        row.tap()

        let detail = app.staticTexts["detailTitle"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertEqual(detail.label, "Kassel → Fulda")
        pause(3)
        snapshot("23-route-details", app)

        app.tabBars.buttons["Statistik"].tap()
        let tripsTile = app.staticTexts["statTrips"]
        XCTAssertTrue(tripsTile.waitForExistence(timeout: 10))
        XCTAssertEqual(tripsTile.label, "6")
        XCTAssertEqual(app.staticTexts["statPlaces"].label, "7")
        XCTAssertEqual(app.staticTexts["currentStreak"].label, "2 Tage")
        XCTAssertEqual(app.staticTexts["longestStreak"].label, "3 Tage")
        pause(1)
        snapshot("24-statistik-tage", app)

        app.buttons["Woche"].tap()
        pause(1)
        snapshot("25-statistik-wochen", app)

        app.buttons["Tag"].tap()
        app.swipeUp()
        pause(1)
        XCTAssertEqual(app.staticTexts["abortRate"].label, "14 %")
        snapshot("26-statistik-unten", app)
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
