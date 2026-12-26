import XCTest

/// The profile photo on the demo build (#459), as a person does it: pick a picture of the system's picker, drag it vertically in
/// Ajustar (the sheet must stay open and the picture must move), keep it, see it in Perfil and Inicio, and take it off.
///
/// Needs at least one picture in the simulator's library; the pictures are invented ones added with `simctl addmedia`.
/// Its own file, so it never collides with `DemoSmokeTests`.
final class DemoProfilePhotoTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(largeText: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-KAppMockProfile", "student", "-KAppResetSession", "YES"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"] }
        app.launch()
        XCTAssertTrue(app.staticTexts["demo-banner"].waitForExistence(timeout: 20))
        let signIn = app.buttons["Ingresar con Microsoft"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 20))
        signIn.tap()
        return app
    }

    private func openPhotoSheet(_ app: XCUIApplication) {
        let tab = app.buttons["Perfil"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let avatar = app.buttons["profile-photo-button"]
        XCTAssertTrue(avatar.waitForExistence(timeout: 20))
        avatar.tap()
        XCTAssertTrue(app.staticTexts["Tu foto"].waitForExistence(timeout: 10))
    }

    private func removePhotoIfThere(_ app: XCUIApplication) {
        let remove = app.buttons["Quitar foto"]
        guard remove.waitForExistence(timeout: 3) else { return }
        remove.tap()
        // The confirmation's button has the same name as the one under it: it is the last.
        let buttons = app.buttons.matching(identifier: "Quitar foto")
        XCTAssertTrue(buttons.element(boundBy: 1).waitForExistence(timeout: 5))
        buttons.element(boundBy: buttons.count - 1).tap()
        XCTAssertTrue(app.buttons["Elegir una foto"].waitForExistence(timeout: 10), "it is taken off")
    }

    private func pickFromTheSystemPicker(_ app: XCUIApplication) {
        app.buttons["Elegir una foto"].tap()
        // The system's picker lives in the app's own tree: its grid cells are images with this identifier.
        let picture = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 30), "the system picker shows the simulator's pictures")
        picture.tap()
        // The first picture after the simulator is switched on waits for the system's Photos service to start, which can take
        // half a minute on a loaded Mac. `waitForExistence` returns as soon as the sheet shows, so a warm run is not slower.
        XCTAssertTrue(app.staticTexts["Ajustar foto"].waitForExistence(timeout: 90), "Ajustar opens on the chosen picture")
    }

    private func run(largeText: Bool) {
        let app = launch(largeText: largeText)
        openPhotoSheet(app)
        removePhotoIfThere(app)
        pickFromTheSystemPicker(app)

        // Zoom in first, so the picture has room to move up and down whatever its shape.
        let slider = app.sliders["Acercar"]
        XCTAssertTrue(slider.exists)
        slider.adjust(toNormalizedSliderPosition: 0.6)
        let frame = app.otherElements["avatar-frame"]
        XCTAssertTrue(frame.waitForExistence(timeout: 5))
        let before = frame.value as? String ?? ""
        let top = frame.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        let bottom = frame.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        top.press(forDuration: 0.1, thenDragTo: bottom)
        XCTAssertTrue(app.staticTexts["Ajustar foto"].exists, "dragging the picture down does not close the sheet")
        XCTAssertNotEqual(frame.value as? String, before, "the picture moved")
        // And up again, which is the page's scroll when the text is large.
        bottom.press(forDuration: 0.1, thenDragTo: top)
        XCTAssertTrue(app.staticTexts["Ajustar foto"].exists)

        app.buttons["Guardar"].tap()
        XCTAssertTrue(app.buttons["Cambiar foto"].waitForExistence(timeout: 20), "it is kept")
        app.buttons["Listo"].tap()

        XCTAssertEqual(app.buttons["profile-photo-button"].label, "Cambiar tu foto", "Perfil shows it")
        app.buttons["Inicio"].tap()
        let home = app.buttons["Abrir tu perfil"]
        XCTAssertTrue(home.waitForExistence(timeout: 20))
        XCTAssertEqual(home.value as? String, "con tu foto", "Inicio shows it")

        app.buttons["Perfil"].tap()
        app.buttons["profile-photo-button"].tap()
        XCTAssertTrue(app.staticTexts["Tu foto"].waitForExistence(timeout: 10))
        removePhotoIfThere(app)
        XCTAssertFalse(app.buttons["Quitar foto"].exists)
    }

    func testPickDragKeepShowAndRemoveAtNormalSize() { run(largeText: false) }

    func testTheSameWithLargeText() { run(largeText: true) }
}
