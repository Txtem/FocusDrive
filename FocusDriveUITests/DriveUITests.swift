import XCTest

/// Fährt Berlin → Hamburg im Zeitraffer und prüft Ankunft, Abbruch und Standort-Regel.
final class DriveUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testArrivalMovesLocationToDestination() {
        // ~3 Std. ÷ 120 ≈ 90 Sekunden: lang genug, dass die Fahrt auch dann noch läuft,
        // wenn XCTest auf dem CI-Simulator lange auf "idle" wartet (die Fahrt animiert jede Sekunde).
        let app = launch(extra: ["-timeScale", "120"])
        startDemoTrip(app)

        XCTAssertTrue(app.staticTexts["remainingTime"].waitForExistence(timeout: 10))
        pause(2)
        snapshot("10-fahrt-auto-folgen", app)

        app.buttons["overviewButton"].tap()
        pause(2)
        snapshot("11-fahrt-gesamtansicht", app)
        XCTAssertTrue(app.buttons["returnToCarButton"].exists)

        let title = app.staticTexts["resultTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 180), "Ankunft wurde nicht angezeigt")
        pause(1)
        snapshot("12-angekommen", app)
        XCTAssertTrue(title.label.contains("Hamburg"))

        app.buttons["resultDoneButton"].tap()
        let startName = app.staticTexts["startName"]
        XCTAssertTrue(startName.waitForExistence(timeout: 10))
        XCTAssertEqual(startName.label, "Hamburg", "Nach Ankunft ist das Ziel der neue Standort")
        XCTAssertFalse(app.buttons["changeStartButton"].exists, "Der Start darf nicht mehr frei wählbar sein")
        pause(2)
        snapshot("13-neuer-standort-hamburg", app)
    }

    func testMapMovesFreelyAndReturnsToTheCar() {
        let app = launch(extra: [])
        startDemoTrip(app)
        XCTAssertTrue(app.staticTexts["remainingTime"].waitForExistence(timeout: 10))
        pause(3)

        let back = app.buttons["returnToCarButton"]
        let car = app.descendants(matching: .any)["car"].firstMatch
        XCTAssertFalse(back.exists, "Beim Folgen braucht es keinen Zurück-Knopf")
        let home = car.frame
        XCTAssertEqual(home.midX, app.frame.midX, accuracy: 3, "Beim Folgen steht das Auto in der Mitte")

        // Karte nach rechts unten ziehen.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.2))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.35))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        if !back.waitForExistence(timeout: 5) {
            // Ein überlasteter CI-Simulator verschluckt selten eine ganze Berührung: einmal wiederholen.
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Nach dem Verschieben fehlt der Zurück-Knopf")
        // ~200 Punkte weit gezogen; das Auto fährt währenddessen ein Stück weiter.
        let moved = car.frame
        XCTAssertGreaterThan(moved.midX - home.midX, 100, "Die Karte ist dem Finger nicht gefolgt")
        pause(4)
        snapshot("18-karte-frei-verschoben", app)
        let later = car.frame
        XCTAssertGreaterThan(hypot(later.midX - home.midX, later.midY - home.midY), 60, "Die Karte darf nicht zum Auto zurückspringen")

        // Auch die zweite Bewegung verschiebt die Karte.
        to.press(forDuration: 0.05, thenDragTo: from, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertLessThan(car.frame.midX - later.midX, -100, "Zweites Verschieben wirkt nicht")

        back.tap()
        pause(3)
        snapshot("19-zurueck-beim-auto", app)
        XCTAssertFalse(back.exists)
        XCTAssertEqual(car.frame.midX, home.midX, accuracy: 3)
        XCTAssertEqual(car.frame.midY, home.midY, accuracy: 3)
    }

    func testAbortKeepsMeAtTheStart() {
        let app = launch(extra: [])
        startDemoTrip(app)

        XCTAssertTrue(app.staticTexts["remainingTime"].waitForExistence(timeout: 10))
        pause(3)
        snapshot("14-fahrt-echtzeit", app)

        app.buttons["abortTripButton"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Abbrechen und'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snapshot("15-abbrechen-nachfrage", app)
        confirm.tap()

        let title = app.staticTexts["resultTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "Fahrt abgebrochen")
        snapshot("16-abgebrochen", app)

        app.buttons["resultDoneButton"].tap()
        let startName = app.staticTexts["startName"]
        XCTAssertTrue(startName.waitForExistence(timeout: 10))
        XCTAssertEqual(startName.label, "Berlin", "Nach Abbruch bleibe ich am Start")
        XCTAssertFalse(app.buttons["changeStartButton"].exists, "Nach der ersten Fahrt ist der Start fest")
        snapshot("17-zurueck-in-berlin", app)
    }

    // MARK: - Hilfen

    private func launch(extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-demoRoute", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
        app.launch()
        return app
    }

    private func startDemoTrip(_ app: XCUIApplication) {
        XCTAssertTrue(app.waitForRoutePreview(), "Routenvorschau nicht erschienen")
        let startButton = app.buttons["startTripButton"]
        startButton.tap()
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
