import SwiftUI
import XCTest
@testable import KApp

/// The report form in each state. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class ReportSheetScreenshots: XCTestCase {
    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private static func mine(_ id: String) -> DamageReport {
        DamageReport(id: id, status: "REPORTED", categoryCode: "PLUMBING", categoryName: "Agua o baños", place: place, reportedOn: "2026-12-23", affectedCount: 1, mine: true, affectedByMe: true, description: "x", dismissalReason: nil)
    }

    private final class Script: DamageReportService, @unchecked Sendable {
        var create: Result<DamageReport, DamageReportProblem> = .failure(.offline)
        var lists: [Result<[DamageReport], DamageReportProblem>] = [.success([])]
        private var reads = 0
        func categories() async throws -> [DamageCategory] {
            [DamageCategory(code: "PLUMBING", name: "Agua o baños"), DamageCategory(code: "LIGHTING", name: "Iluminación"), DamageCategory(code: "ELEVATOR", name: "Ascensor")]
        }
        func reports(filter: ReportFilter, cursor: String?, limit: Int) async throws -> DamageReportPage { DamageReportPage(items: [], nextCursor: nil) }
        func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage {
            let index = reads
            reads += 1
            return DamageReportPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
        func create(_ request: CreateReportRequest) async throws -> DamageReport { try create.get() }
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

    private let text = "La llave del segundo lavamanos no cierra del todo y gotea sin parar."

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize, then: () async -> Void = {}) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 2200 : 1000)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        await then()
        try await Task.sleep(for: .milliseconds(500))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    private func sheet(_ script: Script, text: String? = nil, send: Bool = false, unchecked: Bool = false, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let reports = DamageReportsModel(service: script, map: Buildings())
        await reports.start()
        await reports.choose(building: "EC", floor: "P2")
        let model = reports.sendModel()
        var form = reports.initialForm
        form.categoryCode = "PLUMBING"
        form.description = text ?? self.text
        let image = try await render(ReportSheet(reports: reports, model: model, unchecked: unchecked, form: form) { _ in }, dark: dark, size: size) {
            if send { await model.send(form) }
        }
        return image
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func script(_ create: Result<DamageReport, DamageReportProblem>, lists: [Result<[DamageReport], DamageReportProblem>] = [.success([])]) -> Script { let s = Script(); s.create = create; s.lists = lists; return s }
        let shots: [(String, UIImage)] = [
            ("enviar-listo-claro", try await sheet(script(.failure(.offline)))),
            ("enviar-listo-oscuro", try await sheet(script(.failure(.offline)), dark: true)),
            ("enviar-listo-texto-grande-claro", try await sheet(script(.failure(.offline)), size: .accessibility3)),
            ("enviar-texto-corto-claro", try await sheet(script(.failure(.offline)), text: "Gotea", send: true)),
            ("enviar-sin-poder-leer-antes-claro", try await sheet(script(.failure(.offline), lists: [.failure(.offline)]), send: true)),
            ("enviar-409-mensaje-del-servidor-claro", try await sheet(script(.failure(.conflict(message: "Ya tienes un reporte abierto de esta categoría en este lugar."))), send: true)),
            ("enviar-429-espera-oscuro", try await sheet(script(.failure(.throttled(retryAfterSeconds: 3900))), send: true, dark: true)),
            ("enviar-respuesta-perdida-no-se-ve-claro", try await sheet(script(.failure(.offline), lists: [.success([]), .success([])]), send: true)),
            ("enviar-respuesta-perdida-no-supimos-oscuro", try await sheet(script(.failure(.offline), lists: [.success([]), .failure(.offline)]), send: true, dark: true)),
            ("enviar-no-pudimos-mirar-antes-claro", try await sheet(script(.failure(.offline)), unchecked: true)),
            ("enviar-enviado-claro", try await sheet(script(.success(Self.mine("new"))), send: true)),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
