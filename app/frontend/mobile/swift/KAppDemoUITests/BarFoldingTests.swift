import XCTest

/// The floating bar folds and opens with real drags, and the last row of each tab sits whole above it. The demo build, no
/// server: sign in as a student and drag the screens as a person would.
final class BarFoldingTests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KAppMockProfile", "student", "-KAppResetSession", "YES"]
        app.launch()
        let button = app.buttons["Ingresar con Microsoft"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.buttons["Perfil"].waitForExistence(timeout: 20))
        settle(app)
        return app
    }

    private func settle(_ app: XCUIApplication) {
        let deadline = Date().addingTimeInterval(20)
        while app.activityIndicators.count > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        Thread.sleep(forTimeInterval: 0.8)
    }

    private func folded(_ app: XCUIApplication) -> Bool { app.buttons["Abrir la barra"].exists }

    private func waitFolded(_ app: XCUIApplication, _ expected: Bool, _ message: String, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(4)
        while folded(app) != expected, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertEqual(folded(app), expected, message, line: line)
    }

    /// With `TEST_RUNNER_BAR_SHOTS_DIR` set, the capture lands there; without it nothing is written.
    private func save(_ app: XCUIApplication, _ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["BAR_SHOTS_DIR"] else { return }
        let file = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: file)
    }

    private func dragUp(_ app: XCUIApplication, slow: Bool = true) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
    }

    private func dragDown(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
    }

    func testDownFoldsUpOpensAndMomentumToTheTopOpens() {
        let app = launch()
        app.buttons["Inicio"].tap()
        settle(app)
        waitFolded(app, false, "the bar starts open")
        save(app, "inicio-arriba-abierta")

        dragUp(app)
        waitFolded(app, true, "reading further down folds the bar")
        save(app, "inicio-plegada")

        dragDown(app)
        waitFolded(app, false, "going back up opens it")

        dragUp(app)
        waitFolded(app, true, "folded again")
        // Thrown to the top: the bar is back without the finger going up first.
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        waitFolded(app, false, "reaching the top by momentum opens it")
    }

    func testTappingTheCircleOpensIt() {
        let app = launch()
        app.buttons["Inicio"].tap()
        settle(app)
        dragUp(app)
        waitFolded(app, true, "folded")
        // Let the scroll come to rest: a tap during the deceleration only stops it.
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Abrir la barra"].tap()
        waitFolded(app, false, "a tap on the circle opens it")
        // Open and settled: it is touchable within a moment, and touching it really opens Horario.
        let schedule = app.buttons["Horario"]
        let deadline = Date().addingTimeInterval(4)
        while !schedule.isHittable, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        XCTAssertTrue(schedule.isHittable, "Horario is touchable once the bar is open")
        for tab in ["Perfil", "Semáforo", "Inicio", "Mapa"] { XCTAssertTrue(app.buttons[tab].isHittable, "\(tab) is touchable again") }
        schedule.tap()
        let opened = NSPredicate(format: "isSelected == true")
        expectation(for: opened, evaluatedWith: schedule)
        waitForExpectations(timeout: 5)
    }

    func testTheLastRowOfEachTabIsWholeAboveTheBar() {
        let app = launch()
        for tab in ["Inicio", "Horario", "Perfil"] {
            app.buttons[tab].tap()
            settle(app)
            for _ in 0..<8 { app.swipeUp(velocity: .fast) }
            Thread.sleep(forTimeInterval: 1.5)
            if folded(app) { app.buttons["Abrir la barra"].tap() }
            waitFolded(app, false, "\(tab): the bar is open to measure it")
            let barTop = app.buttons["Perfil"].frame.minY
            let screen = app.frame.height
            let tabNames = ["Perfil", "Semáforo", "Inicio", "Mapa", "Horario"]
            let lowest = app.staticTexts.allElementsBoundByIndex
                .filter { !($0.frame.minY >= barTop && tabNames.contains($0.label)) }
                .map(\.frame)
                .filter { $0.minY > 0 && $0.maxY < screen && !$0.isEmpty }
                .map(\.maxY)
                .max() ?? 0
            XCTAssertGreaterThan(lowest, screen * 0.3, "\(tab) shows content")
            let low = app.staticTexts.allElementsBoundByIndex.filter { $0.frame.maxY > barTop && $0.frame.minY > 0 && $0.frame.maxY < screen }.map { "\($0.label)@\($0.frame.minY)-\($0.frame.maxY)" }
            XCTAssertLessThanOrEqual(lowest, barTop, "\(tab): its last row is whole above the bar \(low)")
            save(app, "\(tab.lowercased())-final")
        }
    }
}
