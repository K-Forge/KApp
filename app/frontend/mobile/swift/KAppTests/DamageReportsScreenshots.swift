import SwiftUI
import XCTest
@testable import KApp

/// "Reportar un daño", looking first, in each state. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class DamageReportsScreenshots: XCTestCase {
    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private static func report(_ id: String, _ category: String, status: String = "VALIDATED", count: Int = 3, joined: Bool = false, mine: Bool = false, text: String? = nil, day: String = "2026-12-22") -> DamageReport {
        DamageReport(id: id, status: status, categoryCode: "X", categoryName: category, place: place, reportedOn: day, affectedCount: count, mine: mine, affectedByMe: joined, description: text, dismissalReason: nil)
    }

    private static let open = [
        report("a", "Agua o baños", status: "VALIDATED", count: 4, text: "La llave del segundo lavamanos no cierra y gotea."),
        report("b", "Iluminación", status: "REPORTED", count: 2, day: "2026-12-23"),
        report("c", "Ascensor", status: "IN_PROGRESS", count: 5, joined: true, text: "El ascensor grande se detiene entre pisos."),
        report("d", "Aseo", status: "REPORTED", count: 1, mine: true, text: "Falta aseo en el pasillo.", day: "2026-12-23"),
        report("e", "Categoría nueva", status: "ALGO_NUEVO", count: 1),
    ]

    private final class Script: DamageReportService, @unchecked Sendable {
        var list: Result<[DamageReport], DamageReportProblem> = .success([])
        var join: Result<Affected, DamageReportProblem> = .failure(.offline)
        /// What the place lists once a join was tried (the report may have left it).
        var afterJoin: Result<[DamageReport], DamageReportProblem>?
        private var joined = false
        func reports(filter: ReportFilter, cursor: String?, limit: Int) async throws -> DamageReportPage { DamageReportPage(items: try (joined ? afterJoin ?? list : list).get(), nextCursor: nil) }
        func addMyself(reportId: String) async throws -> Affected { joined = true; return try join.get() }
    }

    private struct Buildings: MapService {
        func buildings() async throws -> [Building] { [Building(code: "EC", name: "Edificio Central", campus: "Main", floors: [BuildingFloor(code: "P2", name: "Piso 2", level: 2)])] }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
            .fresh(FloorPlan(code: floor, level: 2, name: "Piso 2", width: 10, height: 10, spaces: [FloorSpace(code: "P2-BANOS", name: "Baños", typeCode: "OTHER", shape: [])]), etag: nil)
        }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
    }

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize, then: () async -> Void = {}) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 2200 : 1100)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        await then()
        try await Task.sleep(for: .milliseconds(400))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    private func screen(_ script: Script, choose: Bool = true, space: Bool = false, join: String? = nil, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let model = DamageReportsModel(service: script, map: Buildings())
        await model.start()
        if choose { await model.choose(building: "EC", floor: "P2", space: space ? "P2-BANOS" : nil) }
        return try await render(DamageReportsView(model: model, onClose: {}), dark: dark, size: size) {
            if let join, case .loaded(let items, _, _, _) = model.listing, let report = items.first(where: { $0.id == join }) { await model.toggle(report) }
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func script(_ list: Result<[DamageReport], DamageReportProblem>, join: Result<Affected, DamageReportProblem> = .failure(.offline)) -> Script { let s = Script(); s.list = list; s.join = join; return s }
        let open = Result<[DamageReport], DamageReportProblem>.success(Self.open)
        func gone(_ problem: DamageReportProblem) -> Script { let s = script(open, join: .failure(problem)); s.afterJoin = .success(Array(Self.open.dropFirst())); return s }
        func goneEmpty(_ problem: DamageReportProblem) -> Script { let s = script(.success([Self.open[0]]), join: .failure(problem)); s.afterJoin = .success([]); return s }
        let shots: [(String, UIImage)] = [
            ("reportar-sin-lugar-claro", try await screen(script(open), choose: false)),
            ("reportar-abiertos-claro", try await screen(script(open))),
            ("reportar-abiertos-oscuro", try await screen(script(open), dark: true)),
            ("reportar-abiertos-texto-grande-claro", try await screen(script(open), size: .accessibility3)),
            ("reportar-vacio-claro", try await screen(script(.success([])))),
            ("reportar-no-se-pudo-leer-oscuro", try await screen(script(.failure(.unavailable)), dark: true)),
            ("reportar-espacio-elegido-claro", try await screen(script(open), space: true)),
            ("reportar-409-al-sumarse-reporte-fuera-de-la-lista-claro", try await screen(gone(.conflict(message: "Este reporte ya está cerrado.")), join: "a")),
            ("reportar-404-al-sumarse-lista-vacia-oscuro", try await screen(goneEmpty(.notFound), join: "a", dark: true)),
            ("reportar-respuesta-perdida-al-sumarse-claro", try await screen(script(open, join: .failure(.offline)), join: "a")),
            ("reportar-429-al-sumarse-claro", try await screen(script(open, join: .failure(.throttled(retryAfterSeconds: 900))), join: "a")),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
