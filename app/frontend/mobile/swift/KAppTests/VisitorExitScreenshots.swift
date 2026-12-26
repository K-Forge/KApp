import SwiftUI
import XCTest
@testable import KApp

/// The visitor's Mapa band with "Salir", at normal and accessibility text. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class VisitorExitScreenshots: XCTestCase {
    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let helper = AvatarAdjustScreenshots()
        let band = VStack(spacing: 0) {
            BrandBand(title: "Mapa", topInset: 0) {
                Text("Salir").font(KType.link).foregroundStyle(.white).frame(minWidth: 44, minHeight: 44)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            Spacer()
        }
        let shots: [(String, UIImage)] = [
            ("salir-banda", try await helper.render(band, dark: false, size: .large)),
            ("salir-banda-letra-grande", try await helper.render(band, dark: false, size: .accessibility3)),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
