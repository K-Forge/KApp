import Foundation
import Observation

/// When to leave for a class (#301, #409), the same rules as Android's `Leave.kt`. The map's `walk` goes
/// from one building to the other, straight between their nearest corners: it does not count leaving
/// the room, the stairs or the door, and nothing here invents minutes for that. So the time is a limit,
/// "sal antes de", never an arrival time, and a short gap says "es probable que llegues tarde", never
/// that the person will not make it. Said only when the class right before it that day is in another
/// building and the map gave the walk; every other case says nothing.
enum LeaveAdvice: Equatable {
    /// Leave before `minute` (after midnight): the start minus the walk, an estimate that stops at the building.
    case at(minute: Int, walkMinutes: Int)
    /// The walk alone takes longer than the gap between the two classes.
    case notEnoughTime(gapMinutes: Int, walkMinutes: Int)
}

enum Leave {
    /// The longest wait between two classes for which the class before still says where the person comes from.
    static let maxGapMinutes = 90

    /// The class right before `target` that day, when it is in another building: both buildings known
    /// and different, no more than `maxGapMinutes` apart. A class with no building says nothing,
    /// because "another building" is then not known.
    static func previousInOtherBuilding(_ classes: [ClassOccurrence], _ target: ClassOccurrence) -> ClassOccurrence? {
        guard let start = Clock.minutes(target.startTime), let targetBuilding = target.buildingCode else { return nil }
        let previous = classes
            .filter { (Clock.minutes($0.startTime) ?? .max) < start }
            .max { (Clock.minutes($0.startTime) ?? .min) < (Clock.minutes($1.startTime) ?? .min) }
        guard let previous, let before = previous.buildingCode, before != targetBuilding,
              let end = Clock.minutes(previous.endTime) else { return nil }
        return start - end <= maxGapMinutes ? previous : nil
    }

    static func advice(previous: ClassOccurrence, target: ClassOccurrence, walkMinutes: Int, nowMinute: Int) -> LeaveAdvice? {
        guard let start = Clock.minutes(target.startTime), let end = Clock.minutes(previous.endTime) else { return nil }
        let gap = start - end
        if walkMinutes > gap { return .notEnoughTime(gapMinutes: gap, walkMinutes: walkMinutes) }
        let leaveAt = start - walkMinutes
        // Already past: "Sal antes de las 9:50" at 9:55 is no help.
        return nowMinute >= leaveAt ? nil : .at(minute: leaveAt, walkMinutes: walkMinutes)
    }

    static func text(_ advice: LeaveAdvice) -> String {
        switch advice {
        case .at(let minute, let walk):
            "Sal antes de las \(minute / 60):\(String(format: "%02d", minute % 60)): son unos \(walk) min a pie hasta el edificio, sin contar el trayecto adentro."
        case .notEnoughTime(let gap, let walk):
            "Entre las dos clases hay \(gap) min y solo caminar hasta el otro edificio toma unos \(walk) min: es probable que llegues tarde."
        }
    }

    /// What identifies a walk across days: the same two buildings and room give the same one on Monday and on Friday.
    static func key(_ previous: ClassOccurrence, _ target: ClassOccurrence) -> String? {
        guard let from = previous.buildingCode, let building = target.buildingCode, let room = target.room else { return nil }
        return "\(from)>\(building)/\(room)"
    }

    struct Warning: Equatable {
        let target: ClassOccurrence
        let gapMinutes: Int
        let walkMinutes: Int
        /// Which class it is about, as Android's `schedule_walk_warning`: with three classes in a day, or two days side by side, the name says it.
        var text: String { "Antes de \(CourseName.shown(target.courseName)): \(Leave.text(.notEnoughTime(gapMinutes: gapMinutes, walkMinutes: walkMinutes)))" }
    }

    /// The warnings of one day's `classes`, given the walks the map answered (`walks` by `key`). A walk
    /// longer than the gap means surely no time; a longer gap says nothing. No walk read, no warning.
    /// With `nowMinute` (the day is today), a class that already started gets none.
    static func warnings(_ classes: [ClassOccurrence], walks: [String: Int], nowMinute: Int? = nil) -> [Warning] {
        classes.sorted { (Clock.minutes($0.startTime) ?? .max) < (Clock.minutes($1.startTime) ?? .max) }.compactMap { target in
            if let nowMinute, (Clock.minutes(target.startTime) ?? .max) <= nowMinute { return nil }
            guard let previous = previousInOtherBuilding(classes, target),
                  let key = key(previous, target), let walk = walks[key],
                  case .notEnoughTime(let gap, let minutes)? = advice(previous: previous, target: target, walkMinutes: walk, nowMinute: -1)
            else { return nil }
            return Warning(target: target, gapMinutes: gap, walkMinutes: minutes)
        }
    }
}

/// The walks the map answered, building to building, asked once per pair of buildings and room and
/// shared by Inicio and Horario. A map that does not answer leaves nothing here, and nothing is said.
@Observable
@MainActor
final class Walks {
    private(set) var minutes: [String: Int] = [:]
    private var asked: Set<String> = []
    private let map: MapService

    init(map: MapService) { self.map = map }

    /// Asks for the walk between the buildings of `previous` and `target`, unless it was asked already.
    func ensure(previous: ClassOccurrence, target: ClassOccurrence) async {
        guard let key = Leave.key(previous, target), !asked.contains(key),
              let room = target.room, let building = target.buildingCode, let from = previous.buildingCode else { return }
        asked.insert(key)
        do {
            if let walk = try await map.walk(from: from, to: room, building: building) { minutes[key] = walk.minutes }
        } catch {
            // Not answered: nothing is said, and a later appearance asks again.
            asked.remove(key)
        }
    }

    /// Every pair of one day's classes that could need a walk.
    func ensure(day classes: [ClassOccurrence]) async {
        for target in classes {
            if let previous = Leave.previousInOtherBuilding(classes, target) { await ensure(previous: previous, target: target) }
        }
    }
}
