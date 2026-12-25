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
        /// The demo floor's own spaces: those whose door code, name or type match every word asked.
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage {
            let building = try MapFixtures.buildings()[0]
            var hits: [SpaceHit] = []
            for floor in building.floors {
                let plan = try await self.floor(building: building.code, floor: floor.code, etag: nil)
                guard case .fresh(let read, _) = plan else { continue }
                hits += read.spaces.map { SpaceHit(code: $0.code, doorCode: $0.doorCode, name: $0.name, typeCode: $0.typeCode, typeName: $0.typeName, buildingCode: building.code, floorCode: floor.code, shape: $0.shape) }
            }
            let words = (query ?? "").lowercased().split(separator: " ").map(String.init)
            let found = hits.filter { hit in
                (type == nil || hit.typeCode == type)
                    && words.allSatisfy { [hit.doorCode, hit.name, hit.typeName].compactMap { $0 }.joined(separator: " ").lowercased().contains($0) }
            }
            return SpacePage(content: Array(found.prefix(size)), totalElements: found.count)
        }
        /// Kotlin's demo answer for a room of Edificio Central, whatever room is asked.
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions {
            try JSONDecoder().decode(Directions.self, from: MapFixtures.demo("directions/EC-405\(stepFree ? ".stepfree" : "").json"))
        }
        func spaceTypes() async throws -> [SpaceType] {
            let building = try MapFixtures.buildings()[0]
            guard case .fresh(let read, _) = try await floor(building: building.code, floor: building.startFloor!.code, etag: nil) else { return [] }
            var seen = Set<String>()
            return read.spaces.compactMap { space in
                guard let name = space.typeName, seen.insert(space.typeCode).inserted else { return nil }
                return SpaceType(space.typeCode, name, space.category)
            }
        }
    }

    private func capture(_ service: DemoMap, dark: Bool, typeSize: DynamicTypeSize, typed: String? = nil) async throws -> UIImage {
        let model = MapModel(service: service)
        await model.load()
        await model.search.loadShortcuts()
        if let typed {
            model.search.onQuery(typed)
            await model.search.settled()
        }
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
        let cases: [(String, DemoMap, Bool, DynamicTypeSize, String?)] = [
            ("pantalla-mapa-claro", DemoMap(), false, .large, nil),
            ("pantalla-mapa-oscuro", DemoMap(), true, .large, nil),
            ("pantalla-mapa-texto-grande-claro", DemoMap(), false, .accessibility3, nil),
            ("pantalla-mapa-sin-conexion-claro", DemoMap(offline: true), false, .large, nil),
            ("buscar-resultados-claro", DemoMap(), false, .large, "ba" as String?),
            ("buscar-resultados-oscuro", DemoMap(), true, .large, "ba"),
            ("buscar-resultados-texto-grande-claro", DemoMap(), false, .accessibility3, "ba"),
            ("buscar-sin-resultados-claro", DemoMap(), false, .large, "zzzz"),
        ]
        for (name, service, dark, type, typed) in cases {
            let image = try await capture(service, dark: dark, typeSize: type, typed: typed)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
