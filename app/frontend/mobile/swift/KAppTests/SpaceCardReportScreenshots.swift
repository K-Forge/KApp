import SwiftUI
import XCTest
@testable import KApp

/// The space's card with "Reportar un daño aquí". Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class SpaceCardReportScreenshots: XCTestCase {
    private func card(report: Bool, dark: Bool, size: DynamicTypeSize) async throws -> UIImage {
        let space = FloorSpace(code: "P2-BANOS", name: "Baños", typeCode: "OTHER", shape: [])
        let view = SpaceCard(space: space, floor: "Piso 2", building: "Edificio Central", directions: nil, onReport: report ? {} : nil) {}
            .background(KColor.surface).dynamicTypeSize(size)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 1400 : 380)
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
        let shots: [(String, UIImage)] = [
            ("mapa-reportar-aqui-claro", try await card(report: true, dark: false, size: .large)),
            ("mapa-reportar-aqui-oscuro", try await card(report: true, dark: true, size: .large)),
            ("mapa-reportar-aqui-texto-grande-claro", try await card(report: true, dark: false, size: .accessibility3)),
            ("mapa-sin-reportar-claro", try await card(report: false, dark: false, size: .large)),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
