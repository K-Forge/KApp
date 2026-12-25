import SwiftUI
import XCTest
@testable import KApp

/// "Cómo llegar" on a class's sheet, in the four things the map can say about its room. Written only
/// with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class ClassSheetScreenshots: XCTestCase {

    private func capture(_ occurrence: ClassOccurrence, map: StubMap, dark: Bool, typeSize: DynamicTypeSize) async throws -> UIImage {
        let model = ScheduleModel(service: StubSchedule(), map: map)
        model.open(occurrence)
        try await Task.sleep(for: .milliseconds(300))
        let host = UIHostingController(rootView: ClassSheet(model: model, occurrence: occurrence).dynamicTypeSize(typeSize))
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
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let known = StubMap()
        known.spaces["EC/612"] = .success(ScheduleFixtures.space())
        let missing = StubMap()
        let down = StubMap()
        down.spaces["EC/612"] = .failure(.offline)
        let cases: [(String, ClassOccurrence, StubMap, Bool, DynamicTypeSize)] = [
            ("como-llegar-claro", ScheduleFixtures.occurrence(), known, false, .large),
            ("como-llegar-oscuro", ScheduleFixtures.occurrence(), known, true, .large),
            ("como-llegar-texto-grande-claro", ScheduleFixtures.occurrence(), known, false, .accessibility3),
            ("como-llegar-sin-salon-claro", ScheduleFixtures.occurrence(room: nil), missing, false, .large),
            ("como-llegar-salon-fuera-del-mapa-claro", ScheduleFixtures.occurrence(), missing, false, .large),
            ("como-llegar-mapa-sin-respuesta-claro", ScheduleFixtures.occurrence(), down, false, .large),
        ]
        for (name, occurrence, map, dark, type) in cases {
            let image = try await capture(occurrence, map: map, dark: dark, typeSize: type)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
