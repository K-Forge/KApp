import SwiftUI
import XCTest
@testable import KAppDemo

/// Draws Inicio's map with the demo's campus, and says how long a drawing takes. The pictures are written only when
/// `KAPP_SCREENSHOT_DIR` is set.
@MainActor
final class CampusMapScreenshots: XCTestCase {
    func testTheCampusIsDrawnInTime() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        let ground = await backend.answer(DemoFixtures.request("GET", "api/map/campuses/Sede Principal/ground"))
        let buildings = await backend.answer(DemoFixtures.request("GET", "api/map/buildings"))
        let geometry = try XCTUnwrap(CampusMapGeometry(
            ground: JSONDecoder().decode(CampusGround.self, from: ground.body),
            buildings: JSONDecoder().decode([Building].self, from: buildings.body)
        ))
        let cases = [
            ("campus", CampusMapFocus()),
            ("en-clase", CampusMapFocus(target: "EC", color: "#539392")),
            ("antes-de-salir", CampusMapFocus(target: "EC", origin: "JAAB", color: "#C9D329")),
        ]
        for (name, focus) in cases {
            for dark in [false, true] {
                let renderer = ImageRenderer(content: CampusMapView(geometry: geometry, focus: focus)
                    .frame(width: 390, height: 330)
                    .environment(\.colorScheme, dark ? .dark : .light))
                renderer.scale = 3
                let start = ContinuousClock.now
                let image = try XCTUnwrap(renderer.uiImage)
                let spent = ContinuousClock.now - start
                print("CampusMap \(name) \(dark ? "dark" : "light"): \(spent)")
                if let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] {
                    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
                    try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("mapa-\(name)-\(dark ? "oscuro" : "claro").png"))
                }
            }
        }
    }
}
