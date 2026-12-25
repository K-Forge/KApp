import SwiftUI
import XCTest
@testable import KApp

/// Draws the semáforo screen to PNG files for the pull request, from the invented student of the
/// Kotlin demo on the real 1015 pensum. It does nothing unless `KAPP_SCREENSHOT_DIR` is set, so a
/// normal run never writes a file:
///
///     TEST_RUNNER_KAPP_SCREENSHOT_DIR=/tmp/shots xcodebuild test ... -only-testing:KAppTests/SemaphoreScreenshots
@MainActor
final class SemaphoreScreenshots: XCTestCase {

    private func demo(_ path: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api")
        return try Data(contentsOf: root.appendingPathComponent(path))
    }

    private func sample(source: String) throws -> SemaphoreData {
        let decoder = JSONDecoder()
        let pensum = try decoder.decode(Pensum.self, from: demo("catalog/pensums/1015.json"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: demo("semaphore/me.json")) as? [String: Any])
        json["source"] = source
        let student = try decoder.decode(StudentSemaphore.self, from: JSONSerialization.data(withJSONObject: json))
        let eligible = try decoder.decode([PensumCourse].self, from: demo("semaphore/me/eligible.json"))
        return SemaphoreData(semaphore: student, pensum: pensum, eligible: Set(eligible.map(\.pensumItemCode)))
    }

    private func shot(
        _ name: String, colouring: CanvasColouring = .semester, dark: Bool, mode: SemaphoreMode? = nil,
        typeSize: DynamicTypeSize? = nil, select: String? = nil, plan: Bool = false, scrolled: Bool = false, elective: ElectiveShot? = nil, size: CGSize = CGSize(width: 393, height: 852), test: Bool = true
    ) throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else {
            throw XCTSkip("KAPP_SCREENSHOT_DIR is not set")
        }
        let data = try sample(source: test ? "TEST" : "SINU")
        let planned = plan ? untaken(data) : nil
        let stub = StubSemaphore()
        stub.semaphore = .success(planned?.student ?? data.semaphore)
        stub.pensums[data.semaphore.pensumCode] = data.pensum
        stub.eligible = .success(data.pensum.courses.filter { data.item($0.pensumItemCode)?.status == .eligible })
        // The elective captures: a plan with a choice in the first slot SINU has not filled.
        var slot: String?
        if let elective {
            slot = data.items.first { data.takesAnElective($0) }?.course.pensumItemCode
            stub.electiveBank = try JSONDecoder().decode([ElectiveOffering].self, from: demo("catalog/pensums/1015/electives.json"))
            if let slot, let item = data.item(slot), !elective.code.isEmpty {
                stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: data.pensum.pensumCode, primary: true, placements: [
                    Placement(pensumItemCode: slot, plannedLevel: item.course.level, electiveSinuCode: elective.code, electiveOffered: elective.offered),
                ])])
            }
        }
        if elective != nil, elective?.code.isEmpty == true {
            stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: data.pensum.pensumCode, primary: true, placements: [])])
        }
        let model = SemaphoreModel(service: stub)
        // The line that turns red is far from where the canvas opens: look at it.
        if let planned, let a = data.boxes.first(where: { $0.code == planned.code }),
           let b = data.boxes.first(where: { $0.code == planned.dependent }) {
            model.memory = CanvasMemory(zoom: 0.7, centreX: (a.left + b.left + b.width) / 2, centreY: (a.top + b.top + b.height) / 2 + 120)
        }
        model.colouring = colouring
        model.preferredMode = mode
        let host = UIHostingController(rootView: ScreenshotScreen(model: model, typeSize: typeSize))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        defer { window.isHidden = true }
        let loaded = expectation(description: "loaded")
        Task {
            await model.load(); model.select(select)
            if let code = planned?.code { await self.paintAWrongOrder(model, code: code) }
            if let elective, let slot {
                await model.loadBank()
                if elective.picker { model.openElectivePicker(slot) } else { model.select(slot) }
                // The result next to the choice, outside Planear, with its Deshacer.
                if elective.code.isEmpty { await model.chooseElective("59214", for: slot) }
            }
            try? await Task.sleep(for: .milliseconds(elective == nil ? 600 : 1500)); loaded.fulfill()
        }
        wait(for: [loaded], timeout: 10)
        host.view.layoutIfNeeded()
        // A lazy list grows as it is scrolled: go down until it stops.
        if scrolled { for _ in 0..<4 { try scrollDown(host.view); host.view.layoutIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.3)) } }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The Lista does not follow what was painted, so the capture scrolls it from here, where the
    /// painted course (in the last semester of the palette) is.
    private func scrollDown(_ view: UIView) throws {
        func scrollViews(_ v: UIView) -> [UIScrollView] { (v as? UIScrollView).map { [$0] } ?? [] + v.subviews.flatMap(scrollViews) }
        let list = try XCTUnwrap(scrollViews(view).max { $0.contentSize.height < $1.contentSize.height })
        list.setContentOffset(CGPoint(x: 0, y: max(list.contentSize.height - list.bounds.height + list.adjustedContentInset.bottom, 0)), animated: false)
    }

    /// For the Planear captures: a student who has not taken one course that a pending one needs, so
    /// both can be planned. Invented, like the rest: the demo student has no such pair.
    private func untaken(_ data: SemaphoreData) -> (student: StudentSemaphore, code: String, dependent: String)? {
        let pair = data.links
            .filter { data.item($0.from)?.status == .passed && data.item($0.to)?.status.plannable == true }
            .max { (data.item($0.from)?.level ?? 0) < (data.item($1.from)?.level ?? 0) }
        guard let pair else { return nil }
        let s = data.semaphore
        return (StudentSemaphore(
            programCode: s.programCode, pensumCode: s.pensumCode, currentLevel: s.currentLevel, source: s.source,
            readAt: s.readAt, courses: s.courses.filter { $0.pensumItemCode != pair.from }
        ), pair.from, pair.to)
    }

    /// Starts Planear and puts that course in the last semester of the palette, after what needs it,
    /// so the screen shows the palette and the line it turned red.
    private func paintAWrongOrder(_ model: SemaphoreModel, code: String) async {
        await model.startPlanning(defaultName: "Mi plan")
        guard case .loaded(let data) = model.state, let level = data.palette.last?.level else { return }
        model.choosePen(level)
        await model.paint(code, level: level)
    }

    struct ElectiveShot { let code: String; let offered: Bool; let picker: Bool }
    func testElectivePickerLight() throws {
        try shot("electiva-lista-claro", dark: false, mode: .list, elective: ElectiveShot(code: "59214", offered: true, picker: true))
    }
    func testElectiveChosenWithDeshacer() throws {
        try shot("electiva-resultado-claro", dark: false, mode: .list, elective: ElectiveShot(code: "", offered: true, picker: true))
    }
    func testElectivePickerDark() throws {
        try shot("electiva-lista-oscuro", colouring: .status, dark: true, mode: .list, elective: ElectiveShot(code: "59214", offered: true, picker: true))
    }
    func testElectiveCardNotOfferedLight() throws {
        try shot("electiva-tarjeta-claro", dark: false, mode: .canvas, elective: ElectiveShot(code: "99999", offered: false, picker: false))
    }
    func testElectiveCardNotOfferedDark() throws {
        try shot("electiva-tarjeta-oscuro", colouring: .status, dark: true, mode: .canvas, elective: ElectiveShot(code: "99999", offered: false, picker: false))
    }
    func testPlanLight() throws { try shot("planear-claro", dark: false, mode: .canvas, plan: true) }
    func testPlanList() throws { try shot("planear-lista-claro", dark: false, mode: .list, plan: true, scrolled: true) }
    func testPlanLargeText() throws { try shot("planear-texto-grande", dark: false, mode: .list, typeSize: .accessibility3, plan: true, scrolled: true) }
    func testPlanDark() throws { try shot("planear-oscuro", colouring: .status, dark: true, mode: .canvas, plan: true) }
    func testLightBySemester() throws { try shot("lienzo-semestre-claro", colouring: .semester, dark: false) }
    func testDarkBySemester() throws { try shot("lienzo-semestre-oscuro", colouring: .semester, dark: true) }
    func testLightByStatus() throws { try shot("lienzo-estado-claro", colouring: .status, dark: false) }
    func testDarkByStatus() throws { try shot("lienzo-estado-oscuro", colouring: .status, dark: true) }
    /// Ingeniería de Software I (level 6): it asks for one course and opens two, so its chain stays lit.
    func testChainLight() throws { try shot("cadena-claro", dark: false, mode: .canvas, select: "47022") }
    func testChainDark() throws { try shot("cadena-oscuro", colouring: .status, dark: true, mode: .canvas, select: "47022") }
    func testListCard() throws { try shot("lista-tarjeta-claro", dark: false, mode: .list, select: "47022") }
    /// The card in the sheet with accessibility text: it scrolls instead of cutting.
    func testListCardLargeText() throws { try shot("lista-tarjeta-texto-grande", dark: false, mode: .list, typeSize: .accessibility3, select: "47022") }
    func testListLight() throws { try shot("lista-claro", dark: false, mode: .list) }
    /// A tall one, to show rows with what they ask for.
    func testListTall() throws { try shot("lista-requisitos-claro", dark: false, mode: .list, size: CGSize(width: 393, height: 1500)) }
    func testListDark() throws { try shot("lista-oscuro", dark: true, mode: .list) }
    /// Nobody chose a view: large text opens the Lista by itself.
    func testListLargeText() throws { try shot("lista-texto-grande", dark: false, typeSize: .accessibility3) }
    func testListLargeTextDark() throws { try shot("lista-texto-grande-oscuro", dark: true, typeSize: .accessibility3) }
}

/// The screen as it sits in the app: over the background, with the bar's room left at the bottom.
private struct ScreenshotScreen: View {
    let model: SemaphoreModel
    var typeSize: DynamicTypeSize?

    var body: some View {
        ZStack(alignment: .bottom) {
            KColor.background.ignoresSafeArea()
            SemaphoreView(model: model)
                .transformEnvironment(\.dynamicTypeSize) { if let typeSize { $0 = typeSize } }
            KTabBar(destinations: KAppDestination.visible(to: .student), selection: .semaphore) { _ in }
                .padding(.horizontal, KMetrics.tabBarInset)
                .padding(.bottom, KMetrics.tabBarBottom)
        }
    }
}
