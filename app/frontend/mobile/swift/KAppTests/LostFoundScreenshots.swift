import SwiftUI
import XCTest
@testable import KApp

/// Objetos perdidos, Buscar, in each state, over the contract's own examples. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class LostFoundScreenshots: XCTestCase {

    private struct Answering: LostFoundService {
        var failure: LostFoundProblem?
        var empty = false
        func categories() async throws -> [LostCategory] {
            [LostCategory(code: "KEYS", name: "Llaves", photoAllowed: true), LostCategory(code: "BOTTLE", name: "Termo o botella", photoAllowed: true)]
        }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage {
            if let failure { throw failure }
            if empty { return PublicItemPage(items: [], nextCursor: nil) }
            let place = { (b: String, f: String?, s: String?) in LostPlace(buildingCode: "X", buildingName: b, floorCode: nil, floorName: f, spaceCode: nil, spaceName: s) }
            return PublicItemPage(items: [
                PublicItem(id: "1", categoryCode: "KEYS", categoryName: "Llaves", place: place("Edificio Central", "Piso 2", nil), foundOn: "2026-12-22"),
                PublicItem(id: "2", categoryCode: "BOTTLE", categoryName: "Termo o botella", place: place("CPC 1", "Piso 1", "Cafetería"), foundOn: "2026-12-21"),
                PublicItem(id: "3", categoryCode: "ELECTRONICS", categoryName: "Electrónico", place: place("Bienestar Institucional", "Piso 3", nil), foundOn: "2026-12-15"),
            ], nextCursor: "more")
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

    private func capture(_ service: Answering, dark: Bool, typeSize: DynamicTypeSize, filterCategory: String? = nil) async throws -> UIImage {
        let model = LostFoundModel(service: service, map: Buildings())
        await model.start()
        if let filterCategory { await model.choose(category: filterCategory, building: nil) }
        let host = UIHostingController(rootView: LostFoundView(model: model) {}.dynamicTypeSize(typeSize))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let cases: [(String, Answering, Bool, DynamicTypeSize, String?)] = [
            ("objetos-buscar-claro", Answering(), false, .large, nil),
            ("objetos-buscar-oscuro", Answering(), true, .large, nil),
            ("objetos-buscar-texto-grande-claro", Answering(), false, .accessibility3, nil),
            ("objetos-vacio-claro", Answering(empty: true), false, .large, nil),
            ("objetos-vacio-filtro-claro", Answering(empty: true), false, .large, "KEYS"),
            ("objetos-no-disponible-claro", Answering(failure: .unavailable), false, .large, nil),
            ("objetos-sin-conexion-oscuro", Answering(failure: .offline), true, .large, nil),
            ("objetos-ocupado-claro", Answering(failure: .busy(retryAfterSeconds: 90)), false, .large, nil),
        ]
        for (name, service, dark, size, category) in cases {
            let image = try await capture(service, dark: dark, typeSize: size, filterCategory: category)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
