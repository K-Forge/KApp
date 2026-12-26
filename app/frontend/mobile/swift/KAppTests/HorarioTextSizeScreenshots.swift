import SwiftUI
import XCTest
@testable import KApp

/// Horario at the text sizes just below the accessibility ones (xLarge, xxLarge, xxxLarge), where the
/// axis still draws, to see whether it holds, with made-up data. Written only with
/// `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class HorarioTextSizeScreenshots: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func render(_ view: some View, typeSize: DynamicTypeSize, dark: Bool = false) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(typeSize))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(1200))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let now = calendar.date("2026-09-21")!.addingTimeInterval(9 * 3600)
        let stub = StubSchedule()
        stub.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [
            ScheduleFixtures.occurrence(room: "405", building: "EC", start: "07:00", end: "07:45", course: "CÁLCULO DIFERENCIAL"),
            ScheduleFixtures.occurrence(room: "612", building: "EC", start: "09:30", end: "11:00", course: "REDES DE COMPUTADORES"),
            ScheduleFixtures.occurrence(room: "210", building: "MU", start: "14:00", end: "16:00", course: "DESARROLLO DE APLICACIONES MÓVILES"),
        ]))
        let model = ScheduleModel(service: stub, map: StubMap(), today: now, calendar: calendar, clock: { now })
        await model.load()
        model.show(.twoDays)
        for (name, size) in [("normal", DynamicTypeSize.large), ("xxlarge", .xxLarge)] {
            for dark in [false, true] {
                let image = try await render(ScheduleView(model: model), typeSize: size, dark: dark)
                let png = try XCTUnwrap(image.pngData())
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("horario-dos-dias-\(name)-\(dark ? "oscuro" : "claro").png"))
            }
        }
        let image = try await render(ScheduleView(model: model), typeSize: .xxxLarge)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("horario-selector-xxxlarge-claro.png"))
    }
}
