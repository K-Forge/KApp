import XCTest

/// The demo opens and every screen of every profile starts (#424). It is the one check that runs the
/// demo build as a person would, with no server: sign in, then each tab the profile has.
final class DemoSmokeTests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(profile: String) -> XCUIApplication {
        let app = XCUIApplication()
        // The picker's choice is kept in the defaults under this key; the reset starts at the login.
        app.launchArguments = ["-KAppMockProfile", profile, "-KAppResetSession", "YES"]
        app.launch()
        return app
    }

    private func signIn(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["demo-banner"].waitForExistence(timeout: 20), "the demo says it is an example")
        let button = app.buttons["Ingresar con Microsoft"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
    }

    /// Opens each of the tabs `titles` names and waits for the screen to settle on something other
    /// than an error card.
    private func visit(_ app: XCUIApplication, _ titles: [String], profile: String) {
        for title in titles {
            let tab = app.buttons[title]
            XCTAssertTrue(tab.waitForExistence(timeout: 20), "tab \(title)")
            tab.tap()
            XCTAssertTrue(tab.isSelected || tab.exists, "tab \(title) opens")
            // Let the screen settle on what it shows before it is judged or photographed.
            let deadline = Date().addingTimeInterval(20)
            while app.activityIndicators.count > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
            XCTAssertEqual(app.activityIndicators.count, 0, "\(title) is still loading after 20 s")
            Thread.sleep(forTimeInterval: 1)
            save(app, "\(profile)-\(title)")
            XCTAssertFalse(app.staticTexts["El servidor tuvo un problema. Inténtalo en un momento."].exists, "\(title) fails")
            XCTAssertFalse(app.staticTexts["No pudimos conectar con el servidor. Revisa tu conexión e inténtalo otra vez."].exists, "\(title) is offline")
        }
    }

    /// With `TEST_RUNNER_DEMO_SHOTS_DIR` set, a capture of every screen lands there: how the repository's
    /// pictures of the demo are made. Without it, nothing is written.
    private func save(_ app: XCUIApplication, _ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["DEMO_SHOTS_DIR"] else { return }
        let file = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: file)
    }

    func testAStudentSeesEveryTab() {
        let app = launch(profile: "student")
        signIn(app)
        visit(app, ["Inicio", "Horario", "Mapa", "Semáforo", "Perfil"], profile: "student")
        // The demo lives on a Monday with classes: Inicio is not empty.
        app.buttons["Inicio"].tap()
        let next = NSPredicate(format: "label CONTAINS[c] %@", "Desarrollo de aplicaciones")
        XCTAssertTrue(app.staticTexts.matching(next).firstMatch.waitForExistence(timeout: 20), "the next class is on Inicio")
        let leave = NSPredicate(format: "label CONTAINS[c] %@", "Sal antes de")
        XCTAssertTrue(app.staticTexts.matching(leave).firstMatch.waitForExistence(timeout: 20), "Inicio says when to leave")
    }

    /// Inicio, Más, Objetos perdidos: the list shows objects, "Ver más" brings the third, and Volver returns.
    /// The demo cuts the list in pages of two, so the third is only there after the tap.
    func testAStudentReadsTheLostAndFoundList() {
        let app = launch(profile: "student")
        signIn(app)
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Objetos perdidos")).firstMatch
        XCTAssertTrue(app.buttons["Inicio"].waitForExistence(timeout: 20))
        for _ in 0..<6 where !entry.exists { app.swipeUp() }
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "Más offers Objetos perdidos")
        entry.tap()

        let found = NSPredicate(format: "label BEGINSWITH %@", "Encontrado el")
        let rows = app.staticTexts.matching(found)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20), "the list shows objects")
        XCTAssertTrue(app.staticTexts["demo-banner"].exists, "the strip is also on a full-screen cover")
        XCTAssertEqual(rows.count, 2, "the first page has two objects")
        XCTAssertEqual(app.activityIndicators.count, 0)
        save(app, "student-ObjetosPerdidos")

        let more = app.buttons["Ver más"]
        XCTAssertTrue(more.waitForExistence(timeout: 20))
        more.tap()
        let deadline = Date().addingTimeInterval(20)
        while rows.count < 3, Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertEqual(rows.count, 3, "Ver más brings the third object")
        XCTAssertFalse(more.exists, "the last page has no Ver más")
        save(app, "student-ObjetosPerdidos-todos")

        app.buttons["Volver"].tap()
        XCTAssertTrue(app.buttons["Inicio"].waitForExistence(timeout: 20), "Volver returns to the tabs")
    }

    /// Semáforo, Planear: a pending course moves to another semester, and the move is still there after the
    /// student leaves Semáforo and comes back. It is what a person tries first on the phone.
    func testAStudentMovesACourseInAPlanAndItStaysMoved() {
        let app = launch(profile: "student")
        signIn(app)
        app.buttons["Semáforo"].tap()
        let plan = app.buttons["Planear"]
        XCTAssertTrue(plan.waitForExistence(timeout: 20), "Semáforo offers Planear")
        plan.tap()
        // The Lista has a row per course, which a finger can reach; the canvas draws the same course very small.
        app.buttons["Lista"].tap()

        func course(in semester: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Gerencia de Proyectos TIC", "semestre \(semester)")).firstMatch
        }
        func reveal(_ element: XCUIElement) {
            for _ in 0..<25 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .fast) }
        }
        // The palette goes to semester X and the tap paints the course there.
        let ten = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Semestre X,")).firstMatch
        XCTAssertTrue(ten.waitForExistence(timeout: 20), "the palette offers semester X")
        ten.tap()
        reveal(course(in: "IX"))
        XCTAssertTrue(course(in: "IX").exists, "the course starts in semester IX")
        course(in: "IX").tap()
        XCTAssertTrue(course(in: "X").waitForExistence(timeout: 20), "the course moved to semester X")
        save(app, "student-Planear-movida")
        app.buttons["Listo"].tap()

        app.buttons["Perfil"].tap()
        XCTAssertTrue(app.buttons["Semáforo"].waitForExistence(timeout: 20))
        app.buttons["Semáforo"].tap()
        app.buttons["Lista"].tap()
        reveal(course(in: "X"))
        XCTAssertTrue(course(in: "X").exists, "the move is still there after coming back")
        XCTAssertEqual(app.activityIndicators.count, 0)
    }

    func testAProfessorSeesTheirTabs() {
        let app = launch(profile: "professor")
        signIn(app)
        visit(app, ["Inicio", "Horario", "Mapa", "Perfil"], profile: "professor")
    }

    func testAnAdministrativeMemberSeesTheirTabs() {
        let app = launch(profile: "staffAdmin")
        signIn(app)
        visit(app, ["Inicio", "Mapa", "Perfil"], profile: "staffAdmin")
    }

    func testAMemberWithNoRoleSeesTheMapAndTheProfile() {
        let app = launch(profile: "unassigned")
        signIn(app)
        visit(app, ["Inicio", "Mapa", "Perfil"], profile: "unassigned")
    }
}
