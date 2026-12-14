import XCTest

/// Live Activity auf dem Sperrbildschirm und in der Dynamic Island.
final class LiveActivityUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    func testLockScreenShowsTrip() throws {
        let app = launchAndStartTrip()

        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else {
            throw XCTSkip("Sperrtaste im Simulator nicht verfügbar")
        }
        addTeardownBlock {
            // Entsperren, damit die nächsten Tests nicht auf einem gesperrten Gerät starten.
            XCUIDevice.shared.press(.home)
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            XCUIDevice.shared.press(.home)
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        }
        XCUIDevice.shared.perform(lock)
        pause(4)
        snapshot("30-sperrbildschirm")

        let route = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Berlin → Hamburg'")).firstMatch
        XCTAssertTrue(route.waitForExistence(timeout: 10), "Live Activity nicht auf dem Sperrbildschirm")
        snapshot("33-sperrbildschirm-spaeter")
        _ = app
    }

    func testDynamicIslandWarnsWhenLeavingTheApp() {
        let app = launchAndStartTrip()

        XCUIDevice.shared.press(.home)
        pause(3)
        snapshot("31-dynamic-island-warnung")

        // Lange drücken klappt die Dynamic Island auf.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.025)).press(forDuration: 1.2)
        pause(1.5)
        snapshot("32-dynamic-island-gross")

        // Innerhalb von 30 Sekunden zurück: Die Fahrt läuft weiter.
        app.activate()
        XCTAssertTrue(app.staticTexts["remainingTime"].waitForExistence(timeout: 20), "Fahrt läuft nach Rückkehr nicht weiter")
        XCTAssertFalse(app.staticTexts["resultTitle"].exists, "Fahrt darf bei Rückkehr in 30 s nicht abbrechen")
    }

    // MARK: - Hilfen

    private func launchAndStartTrip() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-demoRoute", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.waitForRoutePreview(), "Routenvorschau nicht erschienen")
        app.buttons["startTripButton"].tap()
        XCTAssertTrue(app.staticTexts["remainingTime"].waitForExistence(timeout: 20))
        pause(2)
        return app
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
