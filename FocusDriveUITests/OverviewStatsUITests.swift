import XCTest

/// Gesamtkarte, hochziehbare Statistik und Trivia mit Beispielfahrten (echte Routen, im Debug-Build angelegt).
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

        app.tabBars.buttons["Statistik"].tap()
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

        // Halb, dann ganz hochziehen.
        let handle = app.buttons["sheetHandle"]
        handle.tap()
        pause(1)
        snapshot("24-statistik-halb", app)
        drag(handle, toHeight: 0.1, app)
        let tripsTile = app.staticTexts["statTrips"]
        XCTAssertTrue(tripsTile.waitForExistence(timeout: 10))
        XCTAssertEqual(tripsTile.label, "6")
        XCTAssertEqual(app.staticTexts["statPlaces"].label, "7")
        XCTAssertEqual(app.staticTexts["currentStreak"].label, "2 Tage")
        XCTAssertEqual(app.staticTexts["longestStreak"].label, "3 Tage")
        pause(1)
        XCTAssertLessThan(handle.frame.minY, app.frame.height * 0.12, "Die Statistik füllt nicht den ganzen Bildschirm")
        snapshot("25-statistik-ganz", app)

        app.buttons["Woche"].tap()
        pause(1)
        snapshot("26-statistik-wochen", app)

        app.buttons["Tag"].tap()
        app.swipeUp()
        pause(1)
        XCTAssertEqual(app.staticTexts["abortRate"].label, "14 %")
        snapshot("27-statistik-unten", app)

        // Trivia: alle Beispielfahrten liegen in Deutschland, zusammen über 500 km.
        app.buttons["Trivia"].tap()
        let germany = app.buttons["country-DE"]
        XCTAssertTrue(germany.waitForExistence(timeout: 20))
        XCTAssertTrue(germany.isHittable, "Trivia muss oben beginnen")
        XCTAssertTrue(germany.label.contains("bis Stufe 3"), germany.label)
        XCTAssertEqual(app.staticTexts["triviaSummary"].label, "1 Land besucht")
        pause(1)
        snapshot("28-trivia-liste", app)

        germany.tap()
        let title = app.staticTexts["countryTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Deutschland")
        pause(4)
        snapshot("29-trivia-karte", app)
        XCTAssertTrue(app.buttons["ring-DE"].exists, "Ring fehlt auf der Karte")
    }

    private func drag(_ element: XCUIElement, toHeight height: CGFloat, _ app: XCUIApplication) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.05,
            thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height)),
            withVelocity: .default,
            thenHoldForDuration: 0.1
        )
        pause(1)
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
