import SwiftUI
import XCTest
@testable import KApp

/// The Mapa screen over Kotlin's demo data. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class MapScreenScreenshots: XCTestCase {

    private struct DemoMap: MapService {
        var offline = false
        func buildings() async throws -> [Building] {
            if offline { throw APIError.offline }
            return try MapFixtures.buildings()
        }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
            .fresh(try JSONDecoder().decode(FloorPlan.self, from: MapFixtures.demo("buildings/\(building)/floors/\(floor).json")), etag: nil)
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
    }

    private func capture(_ service: DemoMap, dark: Bool, typeSize: DynamicTypeSize) async throws -> UIImage {
        let model = MapModel(service: service)
        await model.load()
        let host = UIHostingController(rootView: MapView(model: model).dynamicTypeSize(typeSize))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(800))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let cases: [(String, DemoMap, Bool, DynamicTypeSize)] = [
            ("pantalla-mapa-claro", DemoMap(), false, .large),
            ("pantalla-mapa-oscuro", DemoMap(), true, .large),
            ("pantalla-mapa-texto-grande-claro", DemoMap(), false, .accessibility3),
            ("pantalla-mapa-sin-conexion-claro", DemoMap(offline: true), false, .large),
        ]
        for (name, service, dark, type) in cases {
            let image = try await capture(service, dark: dark, typeSize: type)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
