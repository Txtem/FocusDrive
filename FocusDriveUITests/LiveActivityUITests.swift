import XCTest

/// Die Fahrt läuft weiter, wenn die App nicht offen ist. Sperrbildschirm und Dynamic Island zeigen sie an.
final class LiveActivityUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    func testTripContinuesWhileUsingOtherApps() {
        let app = launchAndStartTrip()

        let leftAt = Date()
        XCUIDevice.shared.press(.home)
        pause(3)
        snapshot("31-dynamic-island")

        // Lange drücken klappt die Dynamic Island auf, die Home-Taste klappt sie wieder zu.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.025)).press(forDuration: 1.2)
        pause(1.5)
        snapshot("32-dynamic-island-gross")
        XCUIDevice.shared.press(.home)

        // Deutlich länger weg als die früheren 30 Sekunden.
        RunLoop.current.run(until: leftAt.addingTimeInterval(60))
        app.activate()
        XCTAssertTrue(app.staticTexts["remainingTime"].waitForExistence(timeout: 20), "Fahrt läuft nach Rückkehr nicht weiter")
        XCTAssertFalse(app.staticTexts["resultTitle"].exists)
        snapshot("34-nach-60-sekunden-zurueck")
    }

    func testArrivalWhileLocked() throws {
        // ~3 Std. ÷ 120 ≈ 90 Sekunden.
        let app = launchAndStartTrip(extra: ["-timeScale", "120"])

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
        XCTAssertTrue(onLockScreen("Berlin → Hamburg").waitForExistence(timeout: 10), "Live Activity fehlt")
        XCTAssertTrue(onLockScreen("Angekommen in Hamburg").waitForExistence(timeout: 180), "Ankunft fehlt auf dem Sperrbildschirm")
        snapshot("33-sperrbildschirm-angekommen")

        app.activate()
        let title = app.staticTexts["resultTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 30), "Bilanz fehlt nach der Ankunft")
        XCTAssertTrue(title.label.contains("Hamburg"))
    }

    // MARK: - Hilfen

    private func onLockScreen(_ text: String) -> XCUIElement {
        springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func launchAndStartTrip(extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-demoRoute", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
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
