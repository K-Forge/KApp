import SwiftUI
import XCTest
@testable import KApp

/// The "Cómo llegar" section of a space's card over Kotlin's demo answers. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class DirectionsScreenshots: XCTestCase {

    private struct Answering: MapService {
        var room = "EC-405"
        var failure: APIError?
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions {
            if let failure { throw failure }
            let name = stepFree ? "\(self.room).stepfree" : self.room
            return try JSONDecoder().decode(Directions.self, from: MapFixtures.demo("directions/\(name).json"))
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func buildings() async throws -> [Building] { [] }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    }

    private func capture(_ service: Answering, dark: Bool, typeSize: DynamicTypeSize, stepFree: Bool = false) async throws -> UIImage {
        let model = DirectionsModel(map: service, target: SpaceTarget(buildingCode: "EC", floorCode: "P4", code: "405"), wings: [BuildingWing(code: "C", name: "Ala central")])
        model.show()
        if stepFree { await model.setStepFree(true) } else { await model.load() }
        let view = ScrollView { DirectionsSection(model: model).padding(16) }
            .background(Color(.secondarySystemBackground))
            .dynamicTypeSize(typeSize)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let cases: [(String, Answering, Bool, DynamicTypeSize, Bool)] = [
            ("indicaciones-claro", Answering(), false, .large, false),
            ("indicaciones-oscuro", Answering(), true, .large, false),
            ("indicaciones-sin-escaleras-claro", Answering(), false, .large, true),
            ("indicaciones-texto-grande-claro", Answering(), false, .accessibility3, false),
            ("indicaciones-solo-edificio-claro", Answering(room: "MU-P2-SALA-COMPUTO-1"), false, .large, false),
            ("indicaciones-sin-mapa-claro", Answering(failure: .notFound), false, .large, false),
            ("indicaciones-sin-conexion-claro", Answering(failure: .offline), false, .large, false),
            ("indicaciones-fallo-oscuro", Answering(failure: .forbidden), true, .large, false),
        ]
        for (name, service, dark, type, stepFree) in cases {
            let image = try await capture(service, dark: dark, typeSize: type, stepFree: stepFree)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
