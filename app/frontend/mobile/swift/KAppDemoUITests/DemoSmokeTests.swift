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

    /// Scrolls until the whole element is above what covers the bottom of the screen, and fails if it cannot. `isHittable`
    /// is not enough: a row half behind the bar is hittable at a point the bar covers, and the tap lands on a tab.
    /// - `behindBar`: the floating tab bar (`KTabBar`, a row of buttons, not a `UITabBar`) is over the screen. Its top edge
    ///   is that of its "Perfil" button, which every profile has, less a margin for the bar's padding and shadow. A full
    ///   screen such as lost objects has no bar: say `false`.
    /// - `behindPalette`: a plan is being edited and its palette is over the list. Its top edge is its "Deshacer" button.
    /// A bar or a palette that is promised and not found is a failure, never the screen's height.
    /// Far away it swipes; near, it drags a short way so as not to pass the element.
    private func scrollClear(_ app: XCUIApplication, _ element: XCUIElement, behindBar: Bool = true, behindPalette: Bool = false,
                             file: StaticString = #filePath, line: UInt = #line) {
        func limit() -> CGFloat? {
            // Scrolling folds the bar into a circle: open it again to find where its top edge is.
            if behindBar, !app.buttons["Perfil"].exists, app.buttons["Abrir la barra"].exists {
                Thread.sleep(forTimeInterval: 1)
                app.buttons["Abrir la barra"].tap()
                Thread.sleep(forTimeInterval: 0.6)
            }
            var edges: [CGFloat] = []
            if behindBar {
                let profile = app.buttons["Perfil"]
                guard profile.exists else { return nil }
                edges.append(profile.frame.minY - 8)
            }
            if behindPalette {
                let undo = app.buttons["Deshacer"]
                guard undo.exists else { return nil }
                edges.append(undo.frame.minY - 8)
            }
            return edges.min() ?? app.frame.height
        }
        func clear() -> Bool {
            guard let limit = limit() else { return false }
            return element.exists && element.frame.maxY < limit && element.frame.minY > app.frame.height * 0.12
        }
        XCTAssertNotNil(limit(), "the bar or the palette that covers the bottom is on screen", file: file, line: line)
        for _ in 0..<40 where !clear() {
            if !element.exists || element.frame.minY > app.frame.height {
                app.swipeUp(velocity: .fast)
            } else {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
                from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
            }
        }
        XCTAssertTrue(clear(), "the element is fully above what covers the bottom", file: file, line: line)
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
        let leave = NSPredicate(format: "label CONTAINS[c] %@", "min a pie")
        XCTAssertTrue(app.staticTexts.matching(leave).firstMatch.waitForExistence(timeout: 20), "Inicio says when to leave")
    }

    /// Horario opens at the current hour without taking its views off the screen.
    func testHorarioOpensWithItsViewsInSight() {
        let app = launch(profile: "student")
        signIn(app)
        XCTAssertTrue(app.buttons["Horario"].waitForExistence(timeout: 20))
        app.buttons["Horario"].tap()
        let week = app.buttons["Semana"]
        XCTAssertTrue(week.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(week.isHittable, "the views stay on screen")
    }

    /// Inicio, Resolver algo, Objetos perdidos: the list shows objects, "Ver más" brings the third, and Volver returns.
    /// The demo cuts the list in pages of two, so the third is only there after the tap.
    func testAStudentReadsTheLostAndFoundList() {
        let app = launch(profile: "student")
        signIn(app)
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Perdí algo")).firstMatch
        XCTAssertTrue(app.buttons["Inicio"].waitForExistence(timeout: 20))
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "Resolver algo offers Perdí algo")
        scrollClear(app, entry)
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
        func reveal(_ element: XCUIElement, planning: Bool) { scrollClear(app, element, behindPalette: planning) }
        // The palette goes to semester X and the tap paints the course there.
        let ten = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Semestre X,")).firstMatch
        XCTAssertTrue(ten.waitForExistence(timeout: 20), "the palette offers semester X")
        ten.tap()
        reveal(course(in: "IX"), planning: true)
        XCTAssertTrue(course(in: "IX").exists, "the course starts in semester IX")
        course(in: "IX").tap()
        XCTAssertTrue(course(in: "X").waitForExistence(timeout: 20), "the course moved to semester X")
        save(app, "student-Planear-movida")
        app.buttons["Listo"].tap()

        app.buttons["Perfil"].tap()
        XCTAssertTrue(app.buttons["Semáforo"].waitForExistence(timeout: 20))
        app.buttons["Semáforo"].tap()
        app.buttons["Lista"].tap()
        reveal(course(in: "X"), planning: false)
        XCTAssertTrue(course(in: "X").exists, "the move is still there after coming back")
        XCTAssertEqual(app.activityIndicators.count, 0)
    }

    private func taller(_ app: XCUIApplication, in semester: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Taller de emprendimiento", "semestre \(semester)")).firstMatch
    }

    /// Starts Planear on the canvas with semester X as the brush. The course "Taller de emprendimiento" (pending,
    /// semester VIII) is in plain sight when the canvas opens, so it is painted with a tap on the canvas itself.
    private func startPaintingOnTheCanvas(_ app: XCUIApplication) {
        app.buttons["Semáforo"].tap()
        XCTAssertTrue(app.buttons["Planear"].waitForExistence(timeout: 20), "Semáforo offers Planear")
        app.buttons["Planear"].tap()
        let ten = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Semestre X,")).firstMatch
        XCTAssertTrue(ten.waitForExistence(timeout: 20), "the palette offers semester X")
        ten.tap()
        XCTAssertTrue(taller(app, in: "VIII").waitForExistence(timeout: 20), "the course starts in semester VIII")
    }

    private func leaveSemaphoreAndComeBack(_ app: XCUIApplication) {
        app.buttons["Listo"].tap()
        app.buttons["Perfil"].tap()
        XCTAssertTrue(app.buttons["Semáforo"].waitForExistence(timeout: 20))
        app.buttons["Semáforo"].tap()
    }

    /// A tap on the canvas paints a course, and the move is still there after leaving and coming back.
    func testATapOnTheCanvasMovesACourse() {
        let app = launch(profile: "student")
        signIn(app)
        startPaintingOnTheCanvas(app)
        taller(app, in: "VIII").tap()
        XCTAssertTrue(taller(app, in: "X").waitForExistence(timeout: 20), "the tap on the canvas moved the course to semester X")
        save(app, "student-Planear-lienzo")
        leaveSemaphoreAndComeBack(app)
        XCTAssertTrue(taller(app, in: "X").waitForExistence(timeout: 20), "the move is still there after coming back")
    }

    /// Deshacer takes the last move back, and the course stays where it was after leaving and coming back.
    func testDeshacerTakesTheMoveBack() {
        let app = launch(profile: "student")
        signIn(app)
        startPaintingOnTheCanvas(app)
        taller(app, in: "VIII").tap()
        XCTAssertTrue(taller(app, in: "X").waitForExistence(timeout: 20), "the course moved to semester X")
        app.buttons["Deshacer"].tap()
        XCTAssertTrue(taller(app, in: "VIII").waitForExistence(timeout: 20), "Deshacer returned it to semester VIII")
        XCTAssertFalse(taller(app, in: "X").exists)
        save(app, "student-Planear-deshacer")
        leaveSemaphoreAndComeBack(app)
        XCTAssertTrue(taller(app, in: "VIII").waitForExistence(timeout: 20), "it is still in VIII after coming back")
        XCTAssertFalse(taller(app, in: "X").exists)
    }

    /// A tap on a course of the canvas, with Planear off, opens its card.
    func testATapOnACourseOpensItsCard() {
        let app = launch(profile: "student")
        signIn(app)
        app.buttons["Semáforo"].tap()
        XCTAssertTrue(taller(app, in: "VIII").waitForExistence(timeout: 20))
        taller(app, in: "VIII").tap()
        XCTAssertTrue(app.staticTexts["No exige otra materia antes"].waitForExistence(timeout: 10), "the card of the course opens")
        save(app, "student-Semaforo-tarjeta")
    }

    /// A tap on a space of the floor plan opens its card.
    func testATapOnARoomOfTheMapOpensItsCard() {
        let app = launch(profile: "student")
        signIn(app)
        app.buttons["Mapa"].tap()
        // Mapa opens on the whole campus; each building has its button at the foot.
        let building = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bienestar Institucional ·")).firstMatch
        XCTAssertTrue(building.waitForExistence(timeout: 20), "the campus offers its buildings")
        save(app, "student-Mapa-campus")
        building.tap()
        XCTAssertTrue(app.buttons["Ocultar los pisos"].waitForExistence(timeout: 20), "the building shows its floors")
        Thread.sleep(forTimeInterval: 2)
        // The stairs, the big block at the top right of the plan of Bienestar Institucional, Piso 1. The tap is
        // relative to the plan, not to the screen, so the menus above it can grow without moving the target.
        let plan = app.otherElements["Plano de Piso 1"]
        XCTAssertTrue(plan.waitForExistence(timeout: 10), "the plan of Piso 1 is on screen")
        plan.coordinate(withNormalizedOffset: CGVector(dx: 0.64, dy: 0.11)).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(app.buttons["Cómo llegar"].waitForExistence(timeout: 10), "the card of the space opens")
        XCTAssertTrue(app.staticTexts["Escalera"].firstMatch.exists, "it is the card of the stairs and not of another space")
        save(app, "student-Mapa-ficha")
    }

    /// Mapa's search is a round glass until it is touched, and again once it is closed.
    func testTheMapSearchOpensFromItsGlassAndGoesBackToIt() {
        let app = launch(profile: "student")
        signIn(app)
        app.buttons["Mapa"].tap()
        let glass = app.buttons["Buscar un salón, un lugar o un servicio"]
        XCTAssertTrue(glass.waitForExistence(timeout: 20), "the glass is on the map")
        XCTAssertFalse(app.textFields["Buscar un salón, un lugar o un servicio"].exists)
        save(app, "student-Mapa-lupa")
        glass.tap()
        XCTAssertTrue(app.textFields["Buscar un salón, un lugar o un servicio"].waitForExistence(timeout: 10), "the field opens")
        save(app, "student-Mapa-lupa-abierta")
        app.buttons["Cerrar la búsqueda"].tap()
        XCTAssertTrue(glass.waitForExistence(timeout: 10), "closing brings the glass back")
    }

    private var cardOfTaller: String { "No exige otra materia antes" }

    /// The pan, the pinch, the double tap, the zoom buttons and the open card keep their own jobs now that a tap
    /// reaches the canvas: none of them selects or paints a course.
    func testTheCanvasKeepsItsOtherGestures() {
        let app = launch(profile: "student")
        signIn(app)
        app.buttons["Semáforo"].tap()
        let box = taller(app, in: "VIII")
        XCTAssertTrue(box.waitForExistence(timeout: 20))
        let card = app.staticTexts[cardOfTaller]
        func noCard(_ why: String) {
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertFalse(card.exists, why)
        }

        // A drag that starts on a course moves the canvas and selects nothing.
        let from = box.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -60, dy: 0)))
        noCard("a drag does not select")

        // A pinch zooms and selects nothing.
        let width = box.frame.width
        app.windows.firstMatch.pinch(withScale: 1.6, velocity: 1)
        noCard("a pinch does not select")
        XCTAssertGreaterThan(box.frame.width, width, "the pinch zoomed in")

        // A double tap zooms and selects nothing.
        let zoomed = box.frame.width
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        noCard("a double tap does not select")
        XCTAssertNotEqual(box.frame.width, zoomed, "the double tap zoomed")

        // Back to the whole plan, a tap selects, and the card and the zoom buttons do not pass taps to the canvas below.
        app.buttons["Ver todo el semáforo"].tap()
        app.buttons["Ver todo el semáforo"].tap()
        XCTAssertTrue(box.waitForExistence(timeout: 10))
        box.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10), "a tap selects")
        app.buttons["Acercar"].tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(card.exists, "the zoom button does not select what is under it")
        card.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(card.exists, "a tap on the card does not select what is under it")
        XCTAssertTrue(app.staticTexts["Taller de emprendimiento"].exists)
    }

    /// With Planear on, a drag over a course paints nothing.
    func testADragDoesNotPaintACourse() {
        let app = launch(profile: "student")
        signIn(app)
        startPaintingOnTheCanvas(app)
        let from = taller(app, in: "VIII").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -60, dy: 0)))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(taller(app, in: "VIII").exists, "the drag left the course where it was")
        XCTAssertFalse(taller(app, in: "X").exists)
    }

    private func openLostAndFound(_ app: XCUIApplication) {
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Perdí algo")).firstMatch
        XCTAssertTrue(app.buttons["Inicio"].waitForExistence(timeout: 20))
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "Resolver algo offers Perdí algo")
        scrollClear(app, entry)
        entry.tap()
    }

    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// Claim an object, see it in Mis reclamos "En revisión", and withdraw it ("Retirado").
    func testAStudentClaimsAnObjectAndWithdrawsTheClaim() {
        let app = launch(profile: "student")
        signIn(app)
        openLostAndFound(app)
        let claim = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reclamar. Termo")).firstMatch
        XCTAssertTrue(claim.waitForExistence(timeout: 20), "the list offers to claim the thermos")
        claim.tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("Es un termo negro con una abolladura en la base")
        app.buttons["Enviar reclamo"].tap()
        XCTAssertTrue(text(app, "Reclamo enviado").waitForExistence(timeout: 20), "the claim was sent")
        save(app, "student-ObjetosPerdidos-reclamo-enviado")
        app.buttons["Ver mis reclamos"].tap()

        XCTAssertTrue(text(app, "En revisión").waitForExistence(timeout: 20), "the new claim is in Mis reclamos, waiting for Reception")
        save(app, "student-MisReclamos-en-revision")
        let withdraw = app.buttons["Retirar reclamo"].firstMatch
        XCTAssertTrue(withdraw.waitForExistence(timeout: 10))
        withdraw.tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "Retirar reclamo")).element(boundBy: app.buttons.matching(NSPredicate(format: "label == %@", "Retirar reclamo")).count - 1).tap()
        XCTAssertTrue(text(app, "Retirado").waitForExistence(timeout: 20), "the withdrawn claim says so")
        XCTAssertFalse(text(app, "En revisión").exists)
        save(app, "student-MisReclamos-retirado")
    }

    /// The confirmed example claim gives a code to collect the object, with its countdown.
    func testAStudentGetsTheCodeToCollectAnObject() {
        let app = launch(profile: "student")
        signIn(app)
        openLostAndFound(app)
        app.buttons["Mis reclamos"].tap()
        XCTAssertTrue(text(app, "Confirmado").waitForExistence(timeout: 20), "the example has a confirmed claim")
        app.buttons["Estoy en el mostrador"].firstMatch.tap()
        XCTAssertTrue(text(app, "Tu código").waitForExistence(timeout: 20), "the sheet of the code opens")
        app.buttons["Pedir mi código"].tap()
        XCTAssertTrue(text(app, "Vence en").waitForExistence(timeout: 20), "the code comes with what is left of its ten minutes")
        Thread.sleep(forTimeInterval: 1)
        save(app, "student-MisReclamos-codigo")
        XCTAssertFalse(text(app, "venció").exists, "it is not expired: the phone counts from the Date of the answer")
    }

    /// Hand an object in with the example Reception code: it is registered, shows in Entregados and in Buscar.
    func testAStudentHandsAnObjectIn() {
        let app = launch(profile: "student")
        signIn(app)
        openLostAndFound(app)
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Encontraste algo")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
        XCTAssertTrue(text(app, "Entregar un objeto").waitForExistence(timeout: 10))

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Elige qué es")).firstMatch.tap()
        app.buttons["Llaves"].tap()
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("Llavero azul con tres llaves")
        app.staticTexts["Entregar un objeto"].tap()
        let building = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Elige el edificio")).firstMatch
        for _ in 0..<4 where !building.isHittable { app.swipeUp() }
        building.tap()
        app.buttons["Edificio Central"].tap()
        let code = app.textFields["Código"]
        for _ in 0..<4 where !code.isHittable { app.swipeUp() }
        code.tap()
        code.typeText("K7QM2XRP")
        save(app, "student-ObjetosPerdidos-entrega-formulario")
        app.staticTexts["Entregar un objeto"].tap()
        app.buttons["Entregar objeto"].tap()
        XCTAssertTrue(text(app, "Entrega registrada").waitForExistence(timeout: 20), "the example code is accepted and the hand-in is registered")
        save(app, "student-ObjetosPerdidos-entrega-registrada")

        app.buttons["Ver entregados"].tap()
        XCTAssertTrue(text(app, "En Recepción").waitForExistence(timeout: 20), "the object is in Entregados, in storage")
        save(app, "student-Entregados-objeto-nuevo")

        app.buttons["Buscar"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Llaves")).firstMatch.waitForExistence(timeout: 20), "the object is in Buscar")
    }

    /// Look at a place with reports, add oneself to one, and send a new report that then shows in the list.
    func testAStudentLooksJoinsAndSendsADamageReport() {
        let app = launch(profile: "student")
        signIn(app)
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reportar un daño")).firstMatch
        XCTAssertTrue(app.buttons["Inicio"].waitForExistence(timeout: 20))
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "Inicio offers Reportar un daño")
        scrollClear(app, entry)
        entry.tap()

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Elige un edificio")).firstMatch.tap()
        app.buttons["Edificio Central"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Piso (opcional)")).firstMatch.tap()
        app.buttons["Piso 2"].tap()
        XCTAssertTrue(text(app, "Ascensor").waitForExistence(timeout: 20), "the floor has open reports")
        save(app, "student-ReportarDano-reportes-del-piso")

        let join = app.buttons["Esto también me afecta"].firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 10))
        join.tap()
        XCTAssertTrue(text(app, "Ya cuentas en este reporte").waitForExistence(timeout: 20), "the count took the student in")
        save(app, "student-ReportarDano-me-sume")

        let new = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reportar uno nuevo")).firstMatch
        for _ in 0..<4 where !new.isHittable { app.swipeUp() }
        new.tap()
        XCTAssertTrue(text(app, "Qué se dañó").waitForExistence(timeout: 10))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Elige una categoría")).firstMatch.tap()
        app.buttons["Proyector o equipo"].tap()
        let editor = app.textViews.firstMatch
        editor.tap()
        editor.typeText("El proyector del salón muestra la imagen partida")
        // By identifier: Inicio, behind, has a service of the same name, and a tap aimed at it lands on the form.
        app.staticTexts["report-sheet-title"].tap()
        let send = app.buttons["Enviar reporte"]
        for _ in 0..<4 where !send.isHittable { app.swipeUp() }
        send.tap()
        XCTAssertTrue(text(app, "Reporte enviado").waitForExistence(timeout: 20), "the report is sent")
        save(app, "student-ReportarDano-enviado")
        app.buttons["Cerrar"].firstMatch.tap()
        XCTAssertTrue(text(app, "Proyector o equipo").waitForExistence(timeout: 20), "the new report is in the floor's list")
        save(app, "student-ReportarDano-lista-con-el-nuevo")

        // Mis reportes: the new report waits for maintenance and, being alone on it, can be withdrawn.
        XCTAssertTrue(text(app, "Reporte enviado").waitForNonExistence(timeout: 20), "the sheet is gone")
        // The list was long and the switch is at its top, scrolled away: bring it back before tapping.
        let mine = app.segmentedControls.buttons["Mis reportes"]
        for _ in 0..<6 where !mine.isHittable { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(mine.isHittable, "the switch to Mis reportes is on screen")
        mine.tap()
        XCTAssertTrue(app.buttons["Retirar reporte"].firstMatch.waitForExistence(timeout: 20), "Mis reportes offers to withdraw the new report")
        save(app, "student-MisReportes-enviado")
        app.buttons["Retirar reporte"].firstMatch.tap()
        app.sheets.buttons["Retirar reporte"].tap()
        XCTAssertTrue(text(app, "Retirado").waitForExistence(timeout: 20), "the report is withdrawn")
        XCTAssertFalse(app.buttons["Retirar reporte"].exists, "a withdrawn report offers nothing")
        save(app, "student-MisReportes-retirado")
    }

    /// The entry to the visitor's form on the login. The only place its wording is written.
    private func visitorEntry(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Tengo un código de visitante")).firstMatch
    }

    /// From the login, fills the visitor's form with the example code and a document, and sends it.
    private func enterAsVisitor(_ app: XCUIApplication, shot: String? = nil) {
        let entry = visitorEntry(app)
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
        let code = app.textFields["KL-V-XXXX-XXXX"]
        XCTAssertTrue(code.waitForExistence(timeout: 10))
        code.tap()
        code.typeText("7K2MQX9P")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Elige el tipo de documento")).firstMatch.tap()
        app.buttons["Cédula de ciudadanía"].tap()
        let number = app.textFields["Solo letras y números"]
        number.tap()
        number.typeText("1032456789")
        let name = app.textFields["Nombre y apellido"]
        name.tap()
        name.typeText("Pepita Perez")
        app.staticTexts["Entrar como visitante"].tap()
        if let shot { save(app, shot) }
        app.buttons["Entrar"].tap()
    }

    /// Enter as a visitor with the example code, see only the map, leave, and find the same code used.
    func testAVisitorEntersWithTheExampleCodeSeesOnlyTheMapAndLeaves() {
        let app = launch(profile: "student")
        XCTAssertTrue(app.staticTexts["demo-banner"].waitForExistence(timeout: 20))
        enterAsVisitor(app, shot: "visitor-formulario")

        XCTAssertTrue(text(app, "Mapa").waitForExistence(timeout: 20), "the visitor opens on the map")
        XCTAssertFalse(app.buttons["Inicio"].exists, "a visitor has no tab bar")
        XCTAssertFalse(app.buttons["Perfil"].exists)
        XCTAssertFalse(app.buttons["Semáforo"].exists)
        XCTAssertTrue(text(app, "Tu pase de visitante termina").exists, "the map says when the pass ends")
        save(app, "visitor-Mapa")

        // Salir: touch, confirm, back at the login.
        app.buttons["Salir del mapa"].tap()
        app.sheets.buttons["Salir"].tap()
        XCTAssertTrue(app.buttons["Ingresar con Microsoft"].waitForExistence(timeout: 20), "leaving the visit goes back to the login")
        XCTAssertFalse(text(app, "Tu pase de visitante termina").exists)

        // The visit ended but the demo does not hear it: the same code answers that it was used.
        enterAsVisitor(app)
        XCTAssertTrue(text(app, "ya se usó").waitForExistence(timeout: 20), "the same code is already used")
        save(app, "visitor-pase-usado")
    }

    func testAProfessorSeesTheirTabs() {
        let app = launch(profile: "professor")
        signIn(app)
        visit(app, ["Inicio", "Horario", "Mapa", "Perfil"], profile: "professor")
    }

    /// Without the academic card, the line under the band once sat half behind it.
    func testAProfessorsProfileStartsBelowItsHeader() {
        let app = launch(profile: "professor")
        signIn(app)
        let tab = app.buttons["Perfil"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20))
        tab.tap()
        let last = app.staticTexts["profile-role"]
        let first = app.buttons["De dónde vienen tus datos"]
        XCTAssertTrue(last.waitForExistence(timeout: 20))
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        // The band's own margin and the content's: 36 points from the chip's text. It was 24 when the band covered it.
        XCTAssertGreaterThanOrEqual(first.frame.minY - last.frame.maxY, 30)
        save(app, "professor-Perfil-top")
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
