import Foundation

// Shapes from docs/api/schedule.openapi.yaml, 2.0.2: a timetable read from SINU, which nothing
// here writes. `room`, `buildingCode` and `subgroup` are always sent and may be null. A null room
// is a real state, no classroom assigned for that stretch, and it is drawn, never hidden.

/// `Schedule`: a person's timetable for one period. `source` is `SINU`, or `TEST` while SINU is
/// not open. The programme, pensum and level are null for a professor.
struct Schedule: Codable, Equatable {
    let period: String
    let programCode: String?
    let pensumCode: String?
    let level: Int?
    let active: Bool
    let source: String
    let readAt: String
    let sections: [Section]

    var isTest: Bool { source == "TEST" }
}

/// `Section`: a course and the group taken, or taught.
struct Section: Codable, Equatable {
    let sectionCode: String
    let sinuCode: String
    let pensumItemCode: String?
    let courseName: String
    let group: String
    let sede: String
    let buildingCode: String?
    let color: String
    let meetings: [Meeting]
}

/// `Meeting`: a weekly slot, taught over `periods` that need not be contiguous.
struct Meeting: Codable, Equatable {
    let dayOfWeek: String
    let startTime: String
    let endTime: String
    /// 45-minute blocks, which is how SINU schedules.
    let blocks: Int
    let periods: [MeetingPeriod]
}

/// `MeetingPeriod`: a date range, both ends inclusive, and the room in force during it.
struct MeetingPeriod: Codable, Equatable {
    let from: String
    let to: String
    let room: String?
}

/// `ClassOccurrence`: one class on one date, already resolved by the server. The room is the one
/// in force that day. What Inicio and the timetable draw.
struct ClassOccurrence: Codable, Equatable, Hashable {
    let sectionCode: String
    let sinuCode: String
    let pensumItemCode: String?
    let courseName: String
    let group: String
    let professor: String
    let startTime: String
    let endTime: String
    let blocks: Int
    let sede: String
    let buildingCode: String?
    let room: String?
    let color: String
}

/// `WeekAgenda`: Monday to Sunday. `days` always carries the seven keys, `MONDAY` to `SUNDAY`.
struct WeekAgenda: Codable, Equatable {
    let weekStart: String
    let weekEnd: String
    let days: [String: [ClassOccurrence]]

    /// The classes of the weekday at `index`, 0 being Monday.
    func classes(onWeekday index: Int) -> [ClassOccurrence] {
        guard WeekAgenda.dayKeys.indices.contains(index) else { return [] }
        return days[WeekAgenda.dayKeys[index]] ?? []
    }

    /// The name of the offline copy of the week that starts on `monday`.
    static func copyName(_ monday: String) -> String { copyPrefix + monday }
    static let copyPrefix = "week-"

    static let dayKeys = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", "SUNDAY"]
}

// Shapes from docs/api/map.openapi.yaml, as far as a class's room needs them.

/// `SpaceDetail`: a space, its floor and a summary of its building.
struct SpaceDetail: Decodable, Equatable {
    let code: String
    /// Exactly as printed on the door. The only code a client shows.
    let doorCode: String?
    let name: String?
    let typeName: String?
    let capacity: Int?
    let effectiveAccessibility: String?
    let note: String?
    let floor: SpaceFloor
    let building: SpaceBuilding
}

extension SpaceDetail {
    /// Where Mapa opens this room: the building and floor the map itself answered, never the timetable's.
    var target: SpaceTarget { SpaceTarget(buildingCode: building.code, floorCode: floor.code, code: code) }
}

/// `Floor`, as far as the room's sheet names it.
struct SpaceFloor: Decodable, Equatable {
    let code: String
    let name: String
}

/// `BuildingSummary`: the building's name is what replaces the sede on a class.
struct SpaceBuilding: Decodable, Equatable {
    let code: String
    let name: String
    let campus: String?
}
