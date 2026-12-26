import SwiftUI
import XCTest
@testable import KApp

/// The hand-in form and "Entregados" in each state. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class HandInScreenshots: XCTestCase {
    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)

    private static func handedIn(_ id: String, _ status: String, _ category: String, day: String) -> HandedInItem {
        HandedInItem(id: id, status: status, categoryCode: "X", categoryName: category, place: place, foundOn: day, handedInAt: "2026-12-22T19:41:07Z")
    }

    private static let mine = [
        handedIn("a", "IN_STORAGE", "Llaves", day: "2026-12-22"),
        handedIn("b", "RESERVED", "Termo o botella", day: "2026-12-20"),
        handedIn("c", "DELIVERED", "Paraguas", day: "2026-12-10"),
    ]

    private final class Script: LostFoundService, @unchecked Sendable {
        var handInAnswer: Result<HandedInItem, LostFoundProblem> = .failure(.offline)
        var lists: [Result<[HandedInItem], LostFoundProblem>] = [.success([])]
        var listSleeps: [Duration?] = []
        private var reads = 0
        func categories() async throws -> [LostCategory] {
            [LostCategory(code: "KEYS", name: "Llaves", photoAllowed: true), LostCategory(code: "BOTTLE", name: "Termo o botella", photoAllowed: true)]
        }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func handIn(_ request: HandInRequest) async throws -> HandedInItem { try handInAnswer.get() }
        func myHandIns(cursor: String?, limit: Int) async throws -> HandedInPage {
            let index = reads
            reads += 1
            if index < listSleeps.count, let wait = listSleeps[index] { try await Task.sleep(for: wait) }
            return HandedInPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
    }

    private struct Buildings: MapService {
        func buildings() async throws -> [Building] { try MapFixtures.buildings() }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
    }

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize, then: () async -> Void = {}) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 2200 : 1150)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        await then()
        try await Task.sleep(for: .milliseconds(300))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    private let now = AppClock.now()
    private func filled(_ change: (inout HandInForm) -> Void = { _ in }) -> HandInForm {
        var form = HandInForm(code: "K7QM2XRP", categoryCode: "KEYS", description: "Llavero azul con tres llaves y un muñeco de goma.", buildingCode: "EC", floorCode: "P2", foundAt: AppClock.now().addingTimeInterval(-3600))
        change(&form)
        return form
    }

    /// The form with `model` already driven to a state by sending `sent` to it first.
    private func sheet(_ script: Script, drive: HandInForm?, form: HandInForm? = nil, dark: Bool = false, size: DynamicTypeSize = .large, wait: Duration = .milliseconds(50)) async throws -> UIImage {
        let lost = LostFoundModel(service: script, map: Buildings())
        await lost.loadOptions()
        let model = HandInModel(service: script)
        let driving = Task { if let drive { await model.send(drive) } }
        try await Task.sleep(for: wait)
        let image = try await render(HandInSheet(lost: lost, model: model, form: form ?? drive) { _ in }, dark: dark, size: size)
        driving.cancel()
        return image
    }

    private func whole(tab: LostFoundView.Tab, script: Script, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let model = LostFoundModel(service: script, map: Buildings())
        return try await render(LostFoundView(model: model, tab: tab) {}, dark: dark, size: size)
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let bad = HandInForm(code: "K7QM2XR0", categoryCode: nil, description: "no", buildingCode: nil, foundAt: AppClock.now().addingTimeInterval(-3600))
        let rejected = Script(); rejected.handInAnswer = .failure(.codeRejected)
        let throttled = Script(); throttled.handInAnswer = .failure(.throttled(retryAfterSeconds: 540))
        let slow = Script(); slow.handInAnswer = .failure(.offline); slow.lists = [.success([]), .success([])]; slow.listSleeps = [nil, .seconds(30)]
        let lost = Script(); lost.lists = [.success([])]
        // A script keeps count of its reads: each capture that needs one gets its own.
        func unsure() -> Script { let s = Script(); s.lists = [.success([]), .failure(.offline)]; return s }
        let sent = Script(); sent.handInAnswer = .success(Self.mine[0]); sent.lists = [.success([])]
        let server = Script(); server.handInAnswer = .failure(.invalid(field: "place.floorCode", message: "Ese piso no existe en este edificio."))
        let unread = Script(); unread.lists = [.failure(.offline)]
        let listing = Script(); listing.lists = [.success(Self.mine)]

        var shots: [(String, UIImage)] = []
        func add(_ name: String, _ image: UIImage) { shots.append((name, image)) }
        add("entrega-vacia-claro", try await sheet(Script(), drive: nil, form: HandInForm(foundAt: AppClock.now())))
        add("entrega-vacia-texto-grande-oscuro", try await sheet(Script(), drive: nil, form: HandInForm(foundAt: AppClock.now()), dark: true, size: .accessibility3))
        add("entrega-errores-por-campo-claro", try await sheet(Script(), drive: bad))
        add("entrega-codigo-rechazado-claro", try await sheet(rejected, drive: filled()))
        add("entrega-codigo-rechazado-oscuro", try await sheet(rejected, drive: filled(), dark: true))
        add("entrega-error-del-servidor-claro", try await sheet(server, drive: filled()))
        add("entrega-espera-429-claro", try await sheet(throttled, drive: filled()))
        add("entrega-espera-429-texto-grande-oscuro", try await sheet(throttled, drive: filled(), dark: true, size: .accessibility3))
        add("entrega-comprobando-claro", try await sheet(slow, drive: filled()))
        add("entrega-no-se-envio-claro", try await sheet(lost, drive: filled()))
        add("entrega-no-sabemos-claro", try await sheet(unsure(), drive: filled()))
        add("entrega-no-sabemos-texto-grande-oscuro", try await sheet(unsure(), drive: filled(), dark: true, size: .accessibility3))
        add("entrega-sin-leer-antes-claro", try await sheet(unread, drive: filled()))
        add("entrega-registrada-claro", try await sheet(sent, drive: filled()))
        add("entregados-lista-claro", try await whole(tab: .handedIn, script: listing))
        add("entregados-lista-oscuro", try await whole(tab: .handedIn, script: listing, dark: true))
        add("entregados-vacio-claro", try await whole(tab: .handedIn, script: Script()))
        add("entregados-sin-conexion-oscuro", try await whole(tab: .handedIn, script: unread, dark: true))
        add("pantalla-entregados-texto-grande-claro", try await whole(tab: .handedIn, script: listing, size: .accessibility3))
        add("pantalla-buscar-con-entregar-claro", try await whole(tab: .search, script: Script()))
        add("pantalla-buscar-con-entregar-texto-grande-oscuro", try await whole(tab: .search, script: Script(), dark: true, size: .accessibility3))
        for (name, image) in shots {
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
