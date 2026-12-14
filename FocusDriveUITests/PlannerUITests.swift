import XCTest

/// Klickt die Planung durch und legt Screenshots ab (werden in CI als Artefakt hochgeladen).
final class PlannerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFirstLaunchSearchAndLongPress() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        let startButton = app.buttons["searchStartButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))
        pause(3)
        snapshot("01-erster-start", app)

        startButton.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Leipzig")

        let result = app.buttons["searchResult"].firstMatch
        guard result.waitForExistence(timeout: 20) else {
            snapshot("02-suche-ohne-treffer", app)
            XCTFail("Keine Suchvorschläge erhalten")
            return
        }
        snapshot("02-suche", app)
        result.tap()

        XCTAssertTrue(app.buttons["searchDestinationButton"].waitForExistence(timeout: 20))
        pause(3)
        snapshot("03-start-gesetzt", app)

        // Langer Druck oben rechts auf die Karte setzt das Ziel.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.22)).press(forDuration: 1.2)
        let distance = app.staticTexts["routeDistance"]
        let error = app.descendants(matching: .any)["routeError"]
        _ = distance.waitForExistence(timeout: 30) || error.exists
        pause(3)
        snapshot("04-ziel-per-langem-druck", app)
        XCTAssertTrue(distance.exists, "Nach langem Druck wurde keine Route angezeigt")
    }

    func testRoutePreviewBerlinHamburg() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-demoRoute"]
        app.launch()

        let distance = app.staticTexts["routeDistance"]
        guard distance.waitForExistence(timeout: 40) else {
            snapshot("05-vorschau-fehler", app)
            XCTFail("Routenvorschau nicht erschienen")
            return
        }
        pause(4)
        snapshot("05-vorschau-berlin-hamburg", app)
        XCTAssertTrue(distance.label.hasSuffix("km"))
        XCTAssertTrue(app.staticTexts["routeDuration"].label.contains("Std."))

        let taskField = app.textFields["taskField"]
        XCTAssertTrue(taskField.exists)
        taskField.tap()
        taskField.typeText("Kapitel 3 lernen\n")
        pause(1)
        snapshot("06-vorschau-mit-aufgabe", app)
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
