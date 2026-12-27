import XCTest

/// The K, the bell and the avatar on Inicio's band each open something (#496), in the demo build.
final class InicioTopBarTests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KAppMockProfile", "student", "-KAppResetSession", "YES"]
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

    func testTheKOpensWhatIsHappeningNow() {
        let app = launch()
        let k = kButton(app)
        XCTAssertTrue(k.waitForExistence(timeout: 20))
        // The demo opens at 17:46 with a class at 18:15 in another building: it is about leaving.
        let deadline = Date().addingTimeInterval(20)
        while !k.label.contains("Sal en"), Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        k.tap()
        XCTAssertTrue(app.staticTexts["Ahora en la universidad"].waitForExistence(timeout: 10))
        save(app, "inicio-k-hoja")
        let open = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ver la clase")).firstMatch
        XCTAssertTrue(open.exists)
        save(app, "inicio-k-hoja")
        open.tap()
        XCTAssertTrue(app.buttons["Cómo llegar"].waitForExistence(timeout: 10) || app.staticTexts["Hora"].waitForExistence(timeout: 10), "the class opens")
    }

    func testTheMapBehindTheBandOpensMapaOnThatBuilding() {
        let app = launch()
        let campus = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Mapa del campus: Edificio Central")).firstMatch
        XCTAssertTrue(campus.waitForExistence(timeout: 20))
        save(app, "inicio-con-mapa")
        campus.tap()
        let mapa = app.buttons["Mapa"]
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: mapa)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
        XCTAssertTrue(app.staticTexts["Edificio Central"].firstMatch.waitForExistence(timeout: 10))
    }

    func testTheBellSaysThereAreNoNoticesYet() {
        let app = launch()
        app.buttons["Avisos"].tap()
        XCTAssertTrue(app.staticTexts["Todavía no recibes avisos en esta app. Cuando los haya, los verás aquí."].waitForExistence(timeout: 10))
    }

    func testTheAvatarOpensTheAccountAndTheProfile() {
        let app = launch()
        app.buttons["Tu cuenta"].tap()
        let profile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mi perfil")).firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        save(app, "inicio-cuenta-hoja")
        profile.tap()
        XCTAssertTrue(app.buttons["profile-photo-button"].waitForExistence(timeout: 10), "Perfil opens")
    }
}
