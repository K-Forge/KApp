import SwiftUI
import XCTest
@testable import KApp

/// "Mis reportes" in each state. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class MyReportsScreenshots: XCTestCase {
    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: "P2", floorName: "Piso 2", spaceCode: nil, spaceName: nil)
    private static func report(_ id: String, _ status: String, count: Int = 1, reason: String? = nil, text: String = "La llave del segundo lavamanos gotea sin parar.") -> DamageReport {
        DamageReport(id: id, status: status, categoryCode: "PLUMBING", categoryName: "Agua o baños", place: place, reportedOn: "2026-12-23", affectedCount: count, mine: true, affectedByMe: true, description: text, dismissalReason: reason)
    }

    private final class Script: DamageReportService, @unchecked Sendable {
        var lists: [Result<[DamageReport], DamageReportProblem>]
        var withdraw: Result<DamageReport, DamageReportProblem> = .failure(.offline)
        private var reads = 0
        init(_ lists: [Result<[DamageReport], DamageReportProblem>]) { self.lists = lists }
        func myReports(cursor: String?, limit: Int) async throws -> DamageReportPage {
            let index = reads
            reads += 1
            return DamageReportPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
        func withdraw(reportId: String) async throws -> DamageReport { try withdraw.get() }
    }

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize) async throws -> UIImage {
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
        try await Task.sleep(for: .milliseconds(900))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    private func shot(_ script: Script, withdrawing id: String? = nil, dark: Bool = false, size: DynamicTypeSize = .large) async throws -> UIImage {
        let model = MyReportsModel(service: script)
        await model.load()
        if let id, case .loaded(let items, _, _, _) = model.listing, let report = items.first(where: { $0.id == id }) { await model.withdraw(report) }
        let view = ScrollView { MyReportsSection(model: model).padding(16) }.background(KColor.background)
        return try await render(view, dark: dark, size: size)
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let all: [DamageReport] = [
            Self.report("a", "REPORTED"),
            Self.report("b", "REPORTED", count: 3),
            Self.report("c", "IN_PROGRESS", count: 2),
            Self.report("d", "DISMISSED", reason: "Ya estaba arreglado cuando mantenimiento llegó."),
            Self.report("e", "RESOLVED"),
            Self.report("f", "ALGO_NUEVO"),
        ]
        let one = [Self.report("a", "REPORTED")]
        let shots: [(String, UIImage)] = [
            ("mis-reportes-lista-claro", try await shot(Script([.success(all)]))),
            ("mis-reportes-lista-oscuro", try await shot(Script([.success(all)]), dark: true)),
            ("mis-reportes-texto-grande-claro", try await shot(Script([.success(all)]), size: .accessibility3)),
            ("mis-reportes-vacio-claro", try await shot(Script([.success([])]))),
            ("mis-reportes-no-se-pudo-leer-claro", try await shot(Script([.failure(.offline)]))),
            ("mis-reportes-retirar-409-claro", try await { let s = Script([.success(one), .success(one)]); s.withdraw = .failure(.conflict(message: "Alguien más ya se sumó a este reporte.")); return try await shot(s, withdrawing: "a") }()),
            ("mis-reportes-retirar-no-supimos-oscuro", try await { let s = Script([.success(one), .failure(.offline)]); return try await shot(s, withdrawing: "a", dark: true) }()),
            ("mis-reportes-retirar-no-se-retiro-claro", try await { let s = Script([.success(one), .success(one)]); return try await shot(s, withdrawing: "a") }()),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
