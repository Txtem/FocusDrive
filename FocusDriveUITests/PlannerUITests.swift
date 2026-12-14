import XCTest

/// Klickt die Planung durch und legt Screenshots ab (werden in CI als Artefakt hochgeladen).
final class PlannerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFirstLaunchSearchAndLongPress() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + germanLocale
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
        dismissKeyboardTip(app)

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
        app.launchArguments = ["-uiTesting", "-demoRoute"] + germanLocale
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
        taskField.typeText("Kapitel 3 lernen")
        dismissKeyboardTip(app)
        pause(1)
        snapshot("06-tippen-tastatur-offen", app)
        taskField.typeText("\n")
        pause(2)
        snapshot("07-vorschau-mit-aufgabe", app)
    }

    /// Deutsche Sprache und Region, damit Karte und Suche wie auf einem deutschen iPhone aussehen.
    private var germanLocale: [String] {
        ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    /// Ein frischer Simulator zeigt beim ersten Tippen einen Hinweis zur Wisch-Tastatur.
    private func dismissKeyboardTip(_ app: XCUIApplication) {
        for title in ["Continue", "Weiter", "Fortfahren"] {
            let button = app.buttons[title]
            if button.waitForExistence(timeout: 1) {
                button.tap()
                return
            }
        }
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
