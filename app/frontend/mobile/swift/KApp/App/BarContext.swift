import Foundation

/// What the capsule beside the folded bar offers. Mirrors `BarContext.kt`.
///
/// Only what has already been read: a timetable that could not be read, is still loading or does not exist says
/// nothing about classes, so it offers `findRoom` and never a class that may be wrong.
enum BarContext: Equatable {
    /// The class next or under way: its name, when, and where. "Cómo llegar" opens its room on Mapa.
    case lesson(ClassOccurrence, startsIn: Int?, place: String?)
    /// No class to point at: the way to look for a room.
    case findRoom

    static let findRoomLabel = "Buscar un salón"
    static let findRoomDetail = "Mapa del campus"
    static let directionsLabel = "Cómo llegar"

    /// The context for what Inicio read, at `now`; nil when the role has no map (`hasMap` false), since the capsule
    /// leads to the map or to a way there. A reading of another day offers a room, never yesterday's classes.
    @MainActor static func make(
        weeks: Loadable<HomeWeeks>,
        calendar: ScheduleCalendar,
        now: Date,
        hasMap: Bool,
        rooms: RoomNames?
    ) -> BarContext? {
        guard hasMap else { return nil }
        guard case .loaded(let loaded) = weeks, calendar.isSameDay(loaded.readAt, now),
              let classes = loaded.classes(on: calendar.calendar.startOfDay(for: now), calendar: calendar)
        else { return .findRoom }
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: now)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        switch DayPlan(classes: classes, minute: minute).focus {
        case .current(let occurrence, _):
            return .lesson(occurrence, startsIn: nil, place: place(of: occurrence, rooms: rooms))
        case .upcoming(let occurrence, let startsIn):
            return .lesson(occurrence, startsIn: max(startsIn, 1), place: place(of: occurrence, rooms: rooms))
        case .allDone, .noClasses:
            return .findRoom
        }
    }

    @MainActor private static func place(of occurrence: ClassOccurrence, rooms: RoomNames?) -> String? {
        occurrence.room.map { _ in RoomText.text(room: occurrence.room, name: rooms?.name(for: occurrence), place: nil) }
    }

    /// "En 25 minutos · Sala 301", or "Ahora · Sala 301" while it is under way.
    var line: String? {
        guard case .lesson(_, let startsIn, let place) = self else { return nil }
        let when = startsIn.map { "En \(Clock.duration($0))" } ?? "Ahora"
        return place.map { "\(when) · \($0)" } ?? when
    }

    /// The same, shortened to fit a narrow capsule: the time gives way ("25 min · Salón 612"), never the room.
    var shortLine: String? {
        guard case .lesson(_, let startsIn, let place) = self else { return nil }
        let when = startsIn.map { Self.shortDuration($0) } ?? "Ahora"
        return place.map { "\(when) · \($0)" } ?? when
    }

    /// "25 min", "1 h", "1 h 15 min".
    static func shortDuration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// What VoiceOver reads: the whole of it, not the summary that fits.
    var spoken: String {
        switch self {
        case .lesson(let occurrence, _, _): "\(CourseName.shown(occurrence.courseName)). \(line ?? ""). \(Self.directionsLabel)"
        case .findRoom: Self.findRoomLabel
        }
    }
}
