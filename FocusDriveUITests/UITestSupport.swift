import XCTest

extension XCUIApplication {
    /// Wartet auf die Routenvorschau. Meldet Apples Routendienst einen Fehler (auf CI-Rechnern
    /// gelegentlich), wird wie von Hand "Erneut versuchen" getippt.
    func waitForRoutePreview(attempts: Int = 4, timeoutPerAttempt: TimeInterval = 30) -> Bool {
        let distance = staticTexts["routeDistance"]
        let retry = buttons["retryButton"]
        for _ in 0..<attempts {
            let deadline = Date().addingTimeInterval(timeoutPerAttempt)
            while Date() < deadline {
                if distance.exists { return true }
                if retry.exists {
                    RunLoop.current.run(until: Date().addingTimeInterval(3))
                    retry.tap()
                    break
                }
                RunLoop.current.run(until: Date().addingTimeInterval(1))
            }
        }
        return distance.exists
    }
}
