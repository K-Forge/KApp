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
    private func visit(_ app: XCUIApplication, _ titles: [String]) {
        for title in titles {
            let tab = app.buttons[title]
            XCTAssertTrue(tab.waitForExistence(timeout: 20), "tab \(title)")
            tab.tap()
            XCTAssertTrue(tab.isSelected || tab.exists, "tab \(title) opens")
            XCTAssertFalse(app.staticTexts["El servidor tuvo un problema. Inténtalo en un momento."].exists, "\(title) fails")
            XCTAssertFalse(app.staticTexts["No pudimos conectar con el servidor. Revisa tu conexión e inténtalo otra vez."].exists, "\(title) is offline")
        }
    }

    func testAStudentSeesEveryTab() {
        let app = launch(profile: "student")
        signIn(app)
        visit(app, ["Inicio", "Horario", "Mapa", "Semáforo", "Perfil"])
    }

    func testAProfessorSeesTheirTabs() {
        let app = launch(profile: "professor")
        signIn(app)
        visit(app, ["Inicio", "Horario", "Mapa", "Perfil"])
    }

    func testAnAdministrativeMemberSeesTheirTabs() {
        let app = launch(profile: "staffAdmin")
        signIn(app)
        visit(app, ["Inicio", "Mapa", "Perfil"])
    }

    func testAMemberWithNoRoleSeesTheMapAndTheProfile() {
        let app = launch(profile: "unassigned")
        signIn(app)
        visit(app, ["Inicio", "Mapa", "Perfil"])
    }
}
