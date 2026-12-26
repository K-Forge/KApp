import SwiftUI
import XCTest
@testable import KApp

/// Ajustar, with an invented picture (colour bands and a drawn figure: never a person). Written only with
/// `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class AvatarAdjustScreenshots: XCTestCase {
    private func invented(_ width: Int, _ height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let colours: [CGColor] = [CGColor(red: 0.95, green: 0.78, blue: 0.4, alpha: 1), CGColor(red: 0.4, green: 0.75, blue: 0.7, alpha: 1), CGColor(red: 0.55, green: 0.45, blue: 0.85, alpha: 1)]
        for (index, colour) in colours.enumerated() {
            context.setFillColor(colour)
            context.fill(CGRect(x: 0, y: CGFloat(index) * CGFloat(height) / 3, width: CGFloat(width), height: CGFloat(height) / 3 + 1))
        }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
        let side = CGFloat(min(width, height)) * 0.34
        context.fillEllipse(in: CGRect(x: CGFloat(width) / 2 - side / 2, y: CGFloat(height) * 0.5, width: side, height: side))
        context.fill(CGRect(x: CGFloat(width) / 2 - side * 0.9, y: CGFloat(height) * 0.12, width: side * 1.8, height: CGFloat(height) * 0.34))
        return context.makeImage()!
    }

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 1500 : 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(800))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let view = AvatarAdjustView(picture: invented(1200, 800), onSave: { _ in }, onCancel: {})
        let tall = AvatarAdjustView(picture: invented(600, 1000), onSave: { _ in }, onCancel: {})
        let shots: [(String, UIImage)] = [
            ("ajustar-claro", try await render(view, dark: false, size: .large)),
            ("ajustar-oscuro", try await render(view, dark: true, size: .large)),
            ("ajustar-vertical-claro", try await render(tall, dark: false, size: .large)),
            ("ajustar-texto-grande-claro", try await render(view, dark: false, size: .accessibility3)),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
