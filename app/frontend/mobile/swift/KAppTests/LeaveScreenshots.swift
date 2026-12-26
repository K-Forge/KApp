import SwiftUI
import XCTest
@testable import KApp

/// Inicio's "Sal antes de las…" and Horario's "es probable que llegues tarde", over a made-up Monday
/// with one walk answered. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class LeaveScreenshots: XCTestCase {

    private struct Walking: MapService {
        let minutes: Int
        func walk(from building: String, to room: String, building target: String) async throws -> Walk? { Walk(metres: 300, minutes: minutes) }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func buildings() async throws -> [Building] { [] }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    }

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func schedule(_ classes: [ClassOccurrence]) -> StubSchedule {
        let stub = StubSchedule()
        stub.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: classes))
        return stub
    }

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
        let before = ScheduleFixtures.occurrence(room: "P2-A", building: "MU", start: "06:30", end: "08:30", course: "CÁLCULO DIFERENCIAL")
        let target = ScheduleFixtures.occurrence(room: "405", building: "EC", start: "09:30", end: "11:00", course: "REDES DE COMPUTADORES")

        let map = Walking(minutes: 4)
        let walks = Walks(map: map)
        let home = HomeModel(service: schedule([before, target]), walks: walks, calendar: calendar)
        for (name, dark, size) in [("cuando-salir-inicio-claro", false, DynamicTypeSize.large), ("cuando-salir-inicio-oscuro", true, .large), ("cuando-salir-inicio-texto-grande-claro", false, .accessibility3)] {
            try write(try await render(ScrollView { DayView(model: home, now: now).padding(16) }.background(KColor.background), dark: dark, typeSize: size), name)
        }

        // Horario: a gap of 10 minutes between two buildings 15 minutes apart on foot.
        let short = ScheduleFixtures.occurrence(room: "405", building: "EC", start: "09:40", end: "11:00", course: "REDES DE COMPUTADORES")
        let late = ScheduleFixtures.occurrence(room: "P2-A", building: "MU", start: "07:30", end: "09:30", course: "CÁLCULO DIFERENCIAL")
        let stub = schedule([late, short])
        let model = ScheduleModel(service: stub, map: Walking(minutes: 15), today: now, calendar: calendar, clock: { now })
        await model.load()
        for (name, dark, size) in [("horario-aviso-claro", false, DynamicTypeSize.large), ("horario-aviso-oscuro", true, .large), ("horario-aviso-texto-grande-claro", false, .accessibility3)] {
            try write(try await render(ScheduleView(model: model), dark: dark, typeSize: size), name)
        }
    }
}
