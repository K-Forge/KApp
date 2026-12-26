import SwiftUI
import XCTest
@testable import KApp

/// The claim form and "Mis reclamos" in each state. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class ClaimsScreenshots: XCTestCase {

    private static let place = LostPlace(buildingCode: "X", buildingName: "Edificio Central", floorCode: nil, floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private static let item = PublicItem(id: "1", categoryCode: "KEYS", categoryName: "Llaves", place: place, foundOn: "2026-12-22")

    private static func claim(_ id: String, _ status: String, _ category: String = "Llaves", day: String = "2026-12-22") -> MyClaim {
        MyClaim(id: id, status: status, item: PublicItem(id: "i" + id, categoryCode: "X", categoryName: category, place: place, foundOn: day), createdAt: "2026-12-23T10:00:00Z", updatedAt: "2026-12-23T10:00:00Z")
    }

    private static let mine = [
        claim("a", "CONFIRMED", "Llaves"),
        claim("b", "PENDING", "Termo o botella", day: "2026-12-21"),
        claim("c", "REJECTED", "Electrónico", day: "2026-12-15"),
        claim("d", "CANCELLED", "Paraguas", day: "2026-12-10"),
        claim("e", "COMPLETED", "Carné", day: "2026-12-05"),
    ]

    private final class Script: LostFoundService, @unchecked Sendable {
        var claimResult: Result<MyClaim, LostFoundProblem> = .failure(.offline)
        var claimSleep: Duration?
        var lists: [Result<[MyClaim], LostFoundProblem>] = [.success([])]
        var listSleeps: [Duration?] = []
        var cancelResult: Result<MyClaim, LostFoundProblem> = .failure(.offline)
        private var reads = 0
        func categories() async throws -> [LostCategory] { [] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func claim(itemId: String, description: String) async throws -> MyClaim {
            if let claimSleep { try await Task.sleep(for: claimSleep) }
            return try claimResult.get()
        }
        func myClaims(cursor: String?, limit: Int) async throws -> MyClaimPage {
            let index = reads
            reads += 1
            if index < listSleeps.count, let wait = listSleeps[index] { try await Task.sleep(for: wait) }
            return MyClaimPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
        func cancel(claimId: String) async throws -> MyClaim { try cancelResult.get() }
    }

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize, then: () async -> Void = {}) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        // Large text is drawn on a taller canvas, so the state a long form puts below the fold is in the capture.
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 2200 : 852)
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

    private let text = "Un llavero azul con tres llaves y una tarjeta de la biblioteca"

    private func sheet(_ script: Script, send: Bool, text: String? = nil, dark: Bool = false, size: DynamicTypeSize = .large, wait: Duration = .milliseconds(100)) async throws -> UIImage {
        let model = ClaimModel(service: script, itemId: "1")
        let typed = text ?? self.text
        let sending = Task { if send { await model.send(typed) } }
        try await Task.sleep(for: wait)
        let image = try await render(ClaimSheet(item: Self.item, model: model, initialText: typed) { _ in }, dark: dark, size: size)
        sending.cancel()
        return image
    }

    private func claimsScreen(_ script: Script, retire: Bool = false, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let model = MyClaimsModel(service: script)
        let view = BandScreen(title: "Objetos perdidos", onRefresh: {}) {
            MyClaimsSection(model: model).padding(.top, 44)
        }
        return try await render(view, dark: dark, size: size) { if retire { await model.retire("b") } }
    }

    private struct Buildings: MapService {
        func buildings() async throws -> [Building] { try MapFixtures.buildings() }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
    }

    private final class Listing: LostFoundService, @unchecked Sendable {
        func categories() async throws -> [LostCategory] { [LostCategory(code: "KEYS", name: "Llaves", photoAllowed: true)] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage {
            PublicItemPage(items: [ClaimsScreenshots.item, PublicItem(id: "2", categoryCode: "BOTTLE", categoryName: "Termo o botella", place: ClaimsScreenshots.place, foundOn: "2026-12-21")], nextCursor: nil)
        }
        func myClaims(cursor: String?, limit: Int) async throws -> MyClaimPage { MyClaimPage(items: ClaimsScreenshots.mine, nextCursor: nil) }
    }

    private func wholeScreen(tab: LostFoundView.Tab, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let model = LostFoundModel(service: Listing(), map: Buildings())
        return try await render(LostFoundView(model: model, tab: tab) {}, dark: dark, size: size)
    }

    // MARK: Delivery code

    private final class Codes: LostFoundService, @unchecked Sendable {
        var answer: Result<IssuedCode, LostFoundProblem>
        init(_ answer: Result<IssuedCode, LostFoundProblem>) { self.answer = answer }
        func categories() async throws -> [LostCategory] { [] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func issueDeliveryCode(claimId: String) async throws -> IssuedCode { try answer.get() }
    }

    private final class Ticker { var now: UInt64 = 1_000 }

    /// The code as the server would send it, with `left` seconds still to run on its own clock.
    private static func issued(left: TimeInterval) -> IssuedCode {
        let server = Date(timeIntervalSince1970: 1_800_000_000)
        return IssuedCode(code: "6BTH4WNC", expiresAt: server.addingTimeInterval(left), serverTime: server)
    }

    private func delivery(_ answer: Result<IssuedCode, LostFoundProblem>, ask: Bool, captured: Bool = false, foreground: Bool = true, spent: Double = 0, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let ticker = Ticker()
        let model = DeliveryModel(service: Codes(answer), nanos: { ticker.now })
        if ask {
            await model.request(claimId: "a")
            ticker.now += UInt64(spent * 1e9)
            model.tick()
        }
        return try await render(DeliverySheet(claim: Self.mine[0], model: model, captured: captured, foreground: foreground) { _ in }, dark: dark, size: size)
    }

    func testDeliveryCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let ok = Result<IssuedCode, LostFoundProblem>.success(Self.issued(left: 585))
        let shots: [(String, UIImage)] = [
            ("codigo-antes-de-pedir-claro", try await delivery(ok, ask: false)),
            ("codigo-mostrado-claro", try await delivery(ok, ask: true)),
            ("codigo-mostrado-oscuro", try await delivery(ok, ask: true, dark: true)),
            ("codigo-mostrado-texto-grande-claro", try await delivery(ok, ask: true, size: .accessibility3)),
            ("codigo-mostrado-texto-grande-oscuro", try await delivery(ok, ask: true, dark: true, size: .accessibility5)),
            ("codigo-ultimo-minuto-claro", try await delivery(ok, ask: true, spent: 540)),
            ("codigo-oculto-pantalla-compartida-oscuro", try await delivery(ok, ask: true, captured: true, dark: true)),
            ("codigo-oculto-app-inactiva-claro", try await delivery(ok, ask: true, foreground: false)),
            ("codigo-vencido-claro", try await delivery(ok, ask: true, spent: 600)),
            ("codigo-no-confirmado-claro", try await delivery(.failure(.conflict), ask: true)),
            ("codigo-sin-conexion-oscuro", try await delivery(.failure(.offline), ask: true, dark: true)),
            ("mis-reclamos-estoy-en-el-mostrador-claro", try await claimsScreen({ let s = Script(); s.lists = [.success(Self.mine)]; return s }())),
            ("mis-reclamos-estoy-en-el-mostrador-texto-grande-claro", try await claimsScreen({ let s = Script(); s.lists = [.success(Self.mine)]; return s }(), size: .accessibility3)),
        ]
        for (name, image) in shots {
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var shots: [(String, UIImage)] = []
        func add(_ name: String, _ image: UIImage) { shots.append((name, image)) }

        let sent = Script(); sent.claimResult = .success(Self.claim("n", "PENDING"))
        add("reclamo-escribiendo-claro", try await sheet(Script(), send: false))
        add("reclamo-escribiendo-oscuro", try await sheet(Script(), send: false, dark: true))
        add("reclamo-muy-corto-claro", try await sheet(Script(), send: true, text: "Llaves"))
        add("reclamo-enviando-claro", try await sheet({ let s = Script(); s.claimSleep = .seconds(30); return s }(), send: true))
        add("reclamo-enviando-texto-grande-oscuro", try await sheet({ let s = Script(); s.claimSleep = .seconds(30); return s }(), send: true, dark: true, size: .accessibility3))
        add("reclamo-comprobando-claro", try await sheet({ let s = Script(); s.lists = [.success([]), .success([])]; s.listSleeps = [nil, .seconds(30)]; return s }(), send: true))
        add("reclamo-no-se-envio-claro", try await sheet(Script(), send: true))
        add("reclamo-no-se-envio-texto-grande-oscuro", try await sheet(Script(), send: true, dark: true, size: .accessibility3))
        add("reclamo-no-sabemos-claro", try await sheet({ let s = Script(); s.lists = [.success([]), .failure(.offline)]; return s }(), send: true))
        add("reclamo-ya-reclamado-claro", try await sheet({ let s = Script(); s.claimResult = .failure(.conflict); s.lists = [.success([]), .success([Self.claim("z", "PENDING", "Llaves")].map { c in MyClaim(id: c.id, status: c.status, item: Self.item, createdAt: c.createdAt, updatedAt: c.updatedAt) })]; return s }(), send: true))
        add("reclamo-no-pudo-leer-antes-claro", try await sheet({ let s = Script(); s.lists = [.failure(.offline)]; return s }(), send: true))
        add("reclamo-rechazo-oscuro", try await sheet({ let s = Script(); s.claimResult = .failure(.conflict); return s }(), send: true, dark: true))
        add("reclamo-enviado-claro", try await sheet(sent, send: true))

        let list = Script(); list.lists = [.success(Self.mine)]
        add("mis-reclamos-claro", try await claimsScreen(list))
        add("mis-reclamos-oscuro", try await claimsScreen(list, dark: true))
        add("mis-reclamos-texto-grande-claro", try await claimsScreen(list, size: .accessibility3))
        add("mis-reclamos-vacio-claro", try await claimsScreen(Script()))
        add("mis-reclamos-sin-conexion-oscuro", try await claimsScreen({ let s = Script(); s.lists = [.failure(.offline)]; return s }(), dark: true))
        add("mis-reclamos-retiro-no-sabemos-claro", try await claimsScreen({ let s = Script(); s.lists = [.success(Self.mine), .failure(.offline)]; return s }(), retire: true))
        add("mis-reclamos-retiro-no-sabemos-texto-grande-oscuro", try await claimsScreen({ let s = Script(); s.lists = [.success(Self.mine), .failure(.offline)]; return s }(), retire: true, dark: true, size: .accessibility3))
        add("mis-reclamos-retiro-rechazado-claro", try await claimsScreen({ let s = Script(); s.cancelResult = .failure(.conflict); s.lists = [.success(Self.mine)]; return s }(), retire: true))

        add("pantalla-buscar-con-reclamar-claro", try await wholeScreen(tab: .search))
        add("pantalla-mis-reclamos-con-selector-claro", try await wholeScreen(tab: .claims))
        add("pantalla-mis-reclamos-con-selector-texto-grande-claro", try await wholeScreen(tab: .claims, size: .accessibility3))
        add("reclamo-no-disponible-claro", try await sheet({ let s = Script(); s.lists = [.failure(.unavailable)]; return s }(), send: true))
        for (name, image) in shots {
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
