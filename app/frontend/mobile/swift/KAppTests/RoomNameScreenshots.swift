import SwiftUI
import XCTest
@testable import KApp

/// A class in `P2-SALA-COMPUTO-1` (the map contract's own example) said by the name the map gives
/// it, in Inicio and Horario, made-up data. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class RoomNameScreenshots: XCTestCase {

    private struct Naming: MapService {
        func space(room: String, buildingCode: String) async throws -> SpaceDetail {
            SpaceDetail(
                code: room, doorCode: room, name: "Sala de cómputo 1", typeName: nil, capacity: nil,
                effectiveAccessibility: nil, note: nil,
                floor: SpaceFloor(code: "P2", name: "Piso 2"),
                building: SpaceBuilding(code: buildingCode, name: "Casa Medio Universitario", campus: nil)
            )
        }
        func buildings() async throws -> [Building] { [] }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    }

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
        try await Task.sleep(for: .milliseconds(1200))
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
        let named = ScheduleFixtures.occurrence(room: "P2-SALA-COMPUTO-1", building: "MU", start: "09:30", end: "11:00", course: "REDES DE COMPUTADORES")
        let door = ScheduleFixtures.occurrence(room: "405", building: "EC", start: "13:00", end: "15:00", course: "CÁLCULO DIFERENCIAL")
        let stub = StubSchedule()
        stub.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [named, door]))
        let rooms = RoomNames(map: Naming())

        let home = HomeModel(service: stub, rooms: rooms, calendar: calendar)
        for (name, dark, size) in [("inicio-claro", false, DynamicTypeSize.large), ("inicio-oscuro", true, .large), ("inicio-texto-grande-claro", false, .accessibility3)] {
            try write(try await render(ScrollView { DayView(model: home, now: now).padding(16) }.background(KColor.background), dark: dark, typeSize: size), "nombre-salon-\(name)")
        }
        let model = ScheduleModel(service: stub, map: Naming(), today: now, calendar: calendar, clock: { now })
        await model.load()
        for (name, dark, size) in [("horario-claro", false, DynamicTypeSize.large), ("horario-oscuro", true, .large), ("horario-texto-grande-claro", false, .accessibility3)] {
            try write(try await render(ScheduleView(model: model), dark: dark, typeSize: size), "nombre-salon-\(name)")
        }
    }
}
