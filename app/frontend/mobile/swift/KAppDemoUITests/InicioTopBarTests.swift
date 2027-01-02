import XCTest

/// The Pulse and the bell on Inicio's band each open something (#496), in the demo build.
final class InicioTopBarTests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func launch(textSize: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KAppMockProfile", "student", "-KAppResetSession", "YES"]
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        let button = app.buttons["Ingresar con Microsoft"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertTrue(app.buttons["Inicio"].waitForExistence(timeout: 20))
        return app
    }

    private func save(_ app: XCUIApplication, _ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["BAR_SHOTS_DIR"] else { return }
        let file = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: file)
    }

    private func kButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Qué pasa ahora")).firstMatch
    }

    private func eventHalf(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Evento ahora")).firstMatch
    }

    /// The demo opens at 17:46 with a class at 18:15 in another building and an event on: the Pulse walks to the class
    /// and carries the event's signal.
    func testTheSignalShowsTheDayAndThePulseTheWay() {
        let app = launch()
        let k = kButton(app)
        XCTAssertTrue(k.waitForExistence(timeout: 20))
        let event = eventHalf(app)
        XCTAssertTrue(event.waitForExistence(timeout: 20))
        save(app, "inicio-pulse-con-senal")
        event.tap()
        let inDay = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "en tu día")).firstMatch
        XCTAssertTrue(inDay.waitForExistence(timeout: 10))
        // It exists even when it is cut off: it also has to fall inside the strip that shows it.
        let strip = app.scrollViews["today-strip"]
        XCTAssertTrue(strip.exists)
        XCTAssertTrue(strip.frame.intersects(inDay.frame), "the event's bar is in sight")
        XCTAssertLessThanOrEqual(inDay.frame.maxY, strip.frame.maxY + 1)
        save(app, "inicio-tu-dia-evento")

        let deadline = Date().addingTimeInterval(20)
        while !k.label.contains("Sal en"), Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        k.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: app.buttons["Mapa"])
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed, "the footsteps go to the way there")
    }

    func testWithVeryLargeTextTheSameBarStandsOverTheScreensOwnGround() {
        let app = launch(textSize: "UICTContentSizeCategoryAccessibilityL")
        XCTAssertTrue(kButton(app).waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Avisos"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Mapa del campus")).firstMatch.exists)
        save(app, "inicio-sin-mapa")
    }

    func testReadingDownMakesTheKSmallAndGoingBackRestoresIt() {
        let app = launch()
        let k = kButton(app)
        XCTAssertTrue(k.waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Mapa del campus")).firstMatch.waitForExistence(timeout: 20))
        save(app, "inicio-arriba")
        let large = k.frame.height

        app.swipeUp(velocity: .slow)
        let small = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in k.frame.height < large - 10 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [small], timeout: 10), .completed)
        save(app, "inicio-desplazado")

        app.swipeDown()
        let back = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in k.frame.height > large - 2 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [back], timeout: 10), .completed)
    }

    func testTheMapAtTheTopOpensMapaOnThatBuilding() {
        let app = launch()
        let campus = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Mapa del campus: Edificio Central")).firstMatch
        XCTAssertTrue(campus.waitForExistence(timeout: 20))
        save(app, "inicio-con-mapa")
        campus.tap()
        let mapa = app.buttons["Mapa"]
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: mapa)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
        // Mapa's buildings are chips, each said with its levels; the one opened is the chosen one.
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Edificio Central ·")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 10))
        XCTAssertTrue(chip.isSelected)
    }

    func testTheBellSaysThereAreNoNotificationsYet() {
        let app = launch()
        app.buttons["Notificaciones"].tap()
        XCTAssertTrue(app.staticTexts["Todavía no recibes notificaciones en esta app. Cuando las haya, las verás aquí."].waitForExistence(timeout: 10))
    }

    /// Opening a notice does not mark it: only the button does.
    func testTheNoticesSlideInAndAreMarkedByHand() {
        let app = launch()
        app.buttons["Avisos"].tap()
        XCTAssertTrue(app.staticTexts["Avisos"].waitForExistence(timeout: 10))
        let mark = app.buttons.matching(NSPredicate(format: "label == %@", "Marcar como leído"))
        XCTAssertTrue(mark.firstMatch.waitForExistence(timeout: 10))
        save(app, "avisos-panel")
        let unread = mark.count
        mark.firstMatch.tap()
        let fewer = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in mark.count < unread }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [fewer], timeout: 10), .completed)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Cerrar avisos"].waitForNonExistence(timeout: 10))
    }

    /// Daños and Objetos perdidos cover the whole app: a drag from their edge does not bring the notices over them.
    func testTheNoticesStayBehindTheFullScreenServices() {
        let app = launch()
        for service in ["Perdí algo", "Reportar un daño"] {
            let tile = app.buttons[service]
            XCTAssertTrue(tile.waitForExistence(timeout: 20), service)
            var swipes = 0
            while !tile.isHittable, swipes < 6 { app.swipeUp(); swipes += 1 }
            tile.tap()
            let back = app.buttons["Volver"]
            XCTAssertTrue(back.waitForExistence(timeout: 10), service)
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
            XCTAssertFalse(app.buttons["Cerrar avisos"].exists, service)
            XCTAssertTrue(back.isHittable, service)
            back.tap()
            XCTAssertTrue(back.waitForNonExistence(timeout: 10), service)
        }
    }
}
