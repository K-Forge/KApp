import SwiftUI
import XCTest
@testable import KApp

/// Draws the demo floors (map-service's seeds, read from Kotlin's assets) the way the screen does.
/// The captures are written only with
///
///     TEST_RUNNER_KAPP_SCREENSHOT_DIR=/tmp/mapa xcodebuild test ... -only-testing:KAppTests/MapScreenshots
///
/// and the pixel checks always run.
@MainActor
final class MapScreenshots: XCTestCase {

    private func floor(_ building: String, _ code: String) throws -> FloorPlan {
        try JSONDecoder().decode(FloorPlan.self, from: MapFixtures.demo("buildings/\(building)/floors/\(code).json"))
    }

    private func render(
        _ plan: FloorPlan, dark: Bool, typeSize: DynamicTypeSize = .large, focus: String? = nil,
        selected: String? = nil, size: CGSize = CGSize(width: 393, height: 852)
    ) throws -> UIImage {
        let screen = FloorCanvasView(plan: plan, selected: selected, focus: focus, bottomInset: 90)
            .dynamicTypeSize(typeSize)
            .frame(width: size.width, height: size.height)
        let host = UIHostingController(rootView: screen)
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    private func save(_ image: UIImage, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The number of pixels of exactly this colour (within a rounding step), left of the zoom buttons.
    private func count(_ image: UIImage, hex: String) throws -> Int {
        let want = try XCTUnwrap(rgb(of: hex))
        let cg = try XCTUnwrap(image.cgImage)
        var data = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &data, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        var found = 0
        for i in stride(from: 0, to: data.count, by: 4) where (i / 4) % cg.width < cg.width * 7 / 10 {
            let got = UInt32(data[i]) << 16 | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2])
            if abs(Int(got >> 16) - Int(want >> 16)) <= 2, abs(Int((got >> 8) & 255) - Int((want >> 8) & 255)) <= 2,
               abs(Int(got & 255) - Int(want & 255)) <= 2 { found += 1 }
        }
        return found
    }

    // MARK: What is drawn

    func testAFloorIsDrawnWithItsCategoryColoursInLightAndDark() throws {
        let plan = try floor("EC", "P1")
        let style = MapStyle.bundled
        for dark in [false, true] {
            let image = try render(plan, dark: dark)
            let categories = Set(plan.placed.compactMap(\.category))
            XCTAssertFalse(categories.isEmpty)
            for category in categories {
                XCTAssertGreaterThan(try count(image, hex: style.categoryColor(category, dark: dark)), 50, "\(category) dark=\(dark)")
            }
            XCTAssertGreaterThan(try count(image, hex: style.floor.pick(dark: dark).background), 500)
        }
    }

    func testAFloorWithNoOutlineIsAllFloorNotABoxOnABackground() throws {
        let plan = try floor("EC", "P3")
        XCTAssertTrue(plan.outline.isEmpty)
        let image = try render(plan, dark: false)
        // Edge pixels of walls and names blend into the background's colour, more as the floor gets more rooms
        // (220 with P3's classrooms drawn); a box on a background would be tens of thousands.
        XCTAssertLessThan(try count(image, hex: MapStyle.bundled.floor.light.background), 1_000)
        XCTAssertGreaterThan(try count(image, hex: MapStyle.bundled.floor.light.fill), 500)
    }

    // MARK: Captures

    func testCaptures() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] != nil, "KAPP_SCREENSHOT_DIR is not set")
        let outlined = try floor("EC", "P1"), open = try floor("EC", "P3"), small = try floor("MU", "P1")
        // A room with a door number, to zoom in on and select: from the data, never named.
        let style = MapStyle.bundled
        let room = try XCTUnwrap(outlined.placed.first { FloorLabels.text($0) != nil && style.typeIcons[$0.typeCode] == nil } ?? outlined.placed.first)
        for dark in [false, true] {
            let theme = dark ? "oscuro" : "claro"
            try save(render(outlined, dark: dark), "piso-con-contorno-ajustado-\(theme)")
            try save(render(outlined, dark: dark, focus: room.code, selected: room.code), "piso-con-contorno-zoom-\(theme)")
            try save(render(open, dark: dark), "piso-sin-contorno-ajustado-\(theme)")
            try save(render(small, dark: dark), "piso-pequeno-ajustado-\(theme)")
        }
        try save(render(outlined, dark: false, typeSize: .accessibility3, focus: room.code), "piso-texto-grande-claro")
    }
}
