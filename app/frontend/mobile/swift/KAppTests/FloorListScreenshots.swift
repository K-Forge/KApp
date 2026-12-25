import SwiftUI
import XCTest
@testable import KApp

/// The floor as a list, drawn from a real demo floor (Kotlin's assets). Written only with
/// `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`; without it the capture skips.
@MainActor
final class FloorListScreenshots: XCTestCase {

    private func capture(_ plan: FloorPlan, dark: Bool, typeSize: DynamicTypeSize, query: String = "") throws -> UIImage {
        let size = CGSize(width: 393, height: 852)
        let screen = NavigationStack {
            FloorListView(plan: plan, bottomInset: 90, query: query).navigationTitle(plan.name).navigationBarTitleDisplayMode(.inline)
        }
        .dynamicTypeSize(typeSize)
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

    func testCaptures() throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        let plan = try JSONDecoder().decode(FloorPlan.self, from: MapFixtures.demo("buildings/EC/floors/P1.json"))
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for (name, dark, type) in [("piso-lista-claro", false, DynamicTypeSize.large), ("piso-lista-oscuro", true, .large), ("piso-lista-texto-grande-claro", false, .accessibility3)] {
            let image = try capture(plan, dark: dark, typeSize: type)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        let typed = try capture(plan, dark: false, typeSize: .accessibility3, query: "aten")
        try XCTUnwrap(typed.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("piso-lista-busqueda-texto-grande-claro.png"))
    }
}
