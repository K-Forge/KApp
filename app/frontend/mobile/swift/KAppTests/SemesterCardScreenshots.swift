import SwiftUI
import XCTest
@testable import KApp

/// Inicio's "Tu semestre" under the day, made-up data. Written only with
/// `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class SemesterCardScreenshots: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func render(_ view: some View, dark: Bool, typeSize: DynamicTypeSize) async throws -> UIImage {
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
        try await Task.sleep(for: .milliseconds(900))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func write(_ image: UIImage, _ name: String) throws {
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        let now = calendar.date("2026-09-21")!.addingTimeInterval(9 * 3600)
        let stub = StubSchedule()
        stub.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [
            ScheduleFixtures.occurrence(room: "405", building: "EC", start: "09:30", end: "11:00", course: "REDES DE COMPUTADORES"),
            ScheduleFixtures.occurrence(room: "612", building: "EC", start: "13:00", end: "15:00", course: "CÁLCULO DIFERENCIAL"),
        ]))
        let home = HomeModel(service: stub, calendar: calendar)
        let figures = try XCTUnwrap(SemesterFigures(ProgressSummary(
            creditsPassed: 60, creditsInProgress: 15, creditsRemaining: 105, totalCredits: 180, percentComplete: 78.9, currentLevel: 5
        )))
        for (name, dark, size) in [("claro", false, DynamicTypeSize.large), ("oscuro", true, .large), ("texto-grande-claro", false, .accessibility3)] {
            let screen = ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DayView(model: home, now: now)
                    SemesterCard(figures: figures) {}
                }
                .padding(16)
            }.background(KColor.background)
            try write(try await render(screen, dark: dark, typeSize: size), "tu-semestre-\(name)")
        }
        // At accessibility sizes the card is far below the day: it is shown alone.
        try write(try await render(
            VStack { SemesterCard(figures: figures) {}.padding(16); Spacer() }.background(KColor.background),
            dark: false, typeSize: .accessibility3
        ), "tu-semestre-tarjeta-texto-grande-claro")
    }
}
