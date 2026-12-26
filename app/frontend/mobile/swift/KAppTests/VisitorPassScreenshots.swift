import SwiftUI
import XCTest
@testable import KApp

/// The visitor pass form, with invented data only (never a real document or name). Written only with
/// `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class VisitorPassScreenshots: XCTestCase {
    private struct Answer: VisitorPassService {
        var problems: [VisitorPassProblem]
        func redeem(code: String, request: VisitorPassRedemptionRequest) async throws -> TokenResponse { throw problems.first ?? .rejected }
    }
    private final class Sequence: VisitorPassService, @unchecked Sendable {
        var problems: [VisitorPassProblem]
        init(_ problems: [VisitorPassProblem]) { self.problems = problems }
        func redeem(code: String, request: VisitorPassRedemptionRequest) async throws -> TokenResponse { throw problems.removeFirst() }
    }

    private func render<V: View>(_ view: V, dark: Bool, size: DynamicTypeSize) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: size.isAccessibilitySize ? 2400 : 1000)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(800))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    private func form(_ service: VisitorPassService, fill: Bool, send: Int = 0, dark: Bool = false, size: DynamicTypeSize = .large, leaveAll: Bool = false) async throws -> UIImage {
        let model = VisitorPassModel(service: service) { _ in }
        if fill {
            model.edit {
                $0.code = "KL-V-7K2M-QX9P"
                $0.documentType = .cc
                $0.documentNumber = "1234567890"
                $0.visitorName = "Visitante de Ejemplo"
            }
        }
        if leaveAll { VisitorPassForm.Field.allCases.forEach(model.leave) }
        for _ in 0..<send { await model.submit() }
        return try await render(VisitorPassView(model: model) {}, dark: dark, size: size)
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let none = Answer(problems: [])
        let shots: [(String, UIImage)] = [
            ("visitante-vacio-claro", try await form(none, fill: false)),
            ("visitante-vacio-oscuro", try await form(none, fill: false, dark: true)),
            ("visitante-vacio-texto-grande-claro", try await form(none, fill: false, size: .accessibility3)),
            ("visitante-lleno-claro", try await form(none, fill: true)),
            ("visitante-errores-claro", try await form(none, fill: false, send: 1)),
            ("visitante-ya-usado-claro", try await form(Answer(problems: [.alreadyRedeemed]), fill: true, send: 1)),
            ("visitante-respuesta-perdida-claro", try await form(Answer(problems: [.outcomeUnknown(offline: true)]), fill: true, send: 1)),
            ("visitante-respuesta-perdida-oscuro", try await form(Answer(problems: [.outcomeUnknown(offline: true)]), fill: true, send: 1, dark: true)),
            ("visitante-respuesta-perdida-texto-grande-claro", try await form(Answer(problems: [.outcomeUnknown(offline: true)]), fill: true, send: 1, size: .accessibility3)),
            ("visitante-primer-intento-pudo-usarlo-claro", try await form(Sequence([.outcomeUnknown(offline: true), .alreadyRedeemed]), fill: true, send: 2)),
            ("visitante-primer-intento-pudo-usarlo-oscuro", try await form(Sequence([.outcomeUnknown(offline: false), .alreadyRedeemed]), fill: true, send: 2, dark: true)),
            ("visitante-429-claro", try await form(Answer(problems: [.throttled(retryAfterSeconds: 3900)]), fill: true, send: 1)),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
