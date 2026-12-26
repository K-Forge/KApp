import Foundation
@testable import KApp

/// A timetable service that answers from memory, and counts what it was asked.
@MainActor
final class StubSchedule: ScheduleService {
    var whole: Result<Schedule, APIError> = .failure(.notFound)
    var weeks: [String: Result<WeekAgenda, APIError>] = [:]
    private(set) var weekCalls: [String] = []
    private(set) var wholeCalls = 0

    func mySchedule() async throws -> Schedule {
        wholeCalls += 1
        return try whole.get()
    }

    func week(containing date: String) async throws -> WeekAgenda {
        weekCalls.append(date)
        return try (weeks[date] ?? .failure(.notFound)).get()
    }
}

/// A map that knows the rooms it was given, by `building/room`.
@MainActor
final class StubMap: MapService {
    var spaces: [String: Result<SpaceDetail, APIError>] = [:]
    private(set) var asked: [String] = []

    func space(room: String, buildingCode: String) async throws -> SpaceDetail {
        asked.append("\(buildingCode)/\(room)")
        return try (spaces["\(buildingCode)/\(room)"] ?? .failure(.notFound)).get()
    }

    func buildings() async throws -> [Building] { [] }
    func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
    func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
    func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }

    func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
        throw APIError.notFound
    }
}

enum ScheduleFixtures {
    static func occurrence(
        room: String? = "612", building: String? = "EC", start: String = "18:15", end: String = "20:30",
        course: String = "DESARROLLO DE APLICACIONES MÓVILES"
    ) -> ClassOccurrence {
        ClassOccurrence(
            sectionCode: "4127", sinuCode: "59035", pensumItemCode: "59035",
            courseName: course, group: "51",
            professor: "GÓMEZ RESTREPO LAURA MARCELA", startTime: start, endTime: end, blocks: 3,
            sede: "Sede Principal", buildingCode: building, room: room, color: "#539392"
        )
    }

    static func week(start: String, end: String, monday: [ClassOccurrence] = []) -> WeekAgenda {
        var days = Dictionary(uniqueKeysWithValues: WeekAgenda.dayKeys.map { ($0, [ClassOccurrence]()) })
        days["MONDAY"] = monday
        return WeekAgenda(weekStart: start, weekEnd: end, days: days)
    }

    static func space(building: String = "EC", name: String = "Edificio Central") -> SpaceDetail {
        SpaceDetail(
            code: "612", doorCode: "612", name: "Aula 612", typeName: "Aula", capacity: 30,
            effectiveAccessibility: "UNKNOWN", note: nil,
            floor: SpaceFloor(code: "P6", name: "Piso 6"),
            building: SpaceBuilding(code: building, name: name, campus: "Sede Principal")
        )
    }

    /// Mondays 18:15-20:30 over two ranges, with a gap in between, as the contract's own example.
    static func schedule() -> Schedule {
        Schedule(
            period: "20262", programCode: "ISIS", pensumCode: "2020", level: 7, active: true,
            source: "TEST", readAt: "2026-09-21T18:20:11Z",
            sections: [Section(
                sectionCode: "4127", sinuCode: "59035", pensumItemCode: "59035",
                courseName: "DESARROLLO DE APLICACIONES MÓVILES", group: "51", sede: "Sede Principal",
                buildingCode: "EC", color: "#539392",
                meetings: [Meeting(
                    dayOfWeek: "MONDAY", startTime: "18:15", endTime: "20:30", blocks: 3,
                    periods: [
                        MeetingPeriod(from: "2026-09-07", to: "2026-09-14", room: "612"),
                        MeetingPeriod(from: "2026-09-28", to: "2026-10-05", room: nil),
                    ]
                )]
            )]
        )
    }
}
