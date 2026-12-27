import Foundation

/// A day's classes as Inicio reads them: what is next, what is over, and the gaps in between.
///
/// Pure arithmetic over `ClassOccurrence`s and the minute of the day, so it is tested without a
/// screen. It never invents a class: everything comes from the timetable.
struct DayPlan: Equatable {

    enum Status: Equatable { case finished, current, upcoming }

    enum Item: Equatable {
        case lesson(ClassOccurrence, Status)
        /// Free time between two classes, in minutes.
        case gap(minutes: Int)
    }

    /// What the card at the top says.
    enum Focus: Equatable {
        /// Nothing today.
        case noClasses
        /// Every class of the day is over.
        case allDone
        case upcoming(ClassOccurrence, startsIn: Int)
        /// `endsAt` is the class's own end time, as written.
        case current(ClassOccurrence, endsAt: String)
    }

    let items: [Item]
    /// Classes whose start and end cannot be read, or do not make a span: listed apart, never given an hour.
    let untimed: [ClassOccurrence]
    let focus: Focus

    /// Whether a class's start and end can be read and make a span, as `NowModel` asks of them.
    static func isTimed(_ occurrence: ClassOccurrence) -> Bool {
        guard let start = Clock.minutes(occurrence.startTime), let end = Clock.minutes(occurrence.endTime) else { return false }
        return end > start
    }

    /// `minute` is the minute of the day, 0 to 1439.
    init(classes: [ClassOccurrence], minute: Int) {
        untimed = classes.filter { !Self.isTimed($0) }
        let ordered = classes
            .filter(Self.isTimed)
            .map { (occurrence: $0, start: Clock.minutes($0.startTime) ?? 0, end: Clock.minutes($0.endTime) ?? 0) }
            .sorted { ($0.start, $0.end) < ($1.start, $1.end) }

        var items: [Item] = []
        var coveredUntil: Int?
        var current: ClassOccurrence?
        var next: (ClassOccurrence, Int)?
        for entry in ordered {
            // Two classes never overlap (SINU does not enrol a student in clashing ones), but whatever
            // comes to share the timetable later, an event or a club meeting, must not invent free time:
            // free time starts after the latest end so far.
            if let covered = coveredUntil, entry.start > covered {
                items.append(.gap(minutes: entry.start - covered))
            }
            coveredUntil = max(coveredUntil ?? entry.end, entry.end)

            let status: Status
            if minute >= entry.end {
                status = .finished
            } else if minute >= entry.start {
                status = .current
                if current == nil { current = entry.occurrence }
            } else {
                status = .upcoming
                if next == nil { next = (entry.occurrence, entry.start - minute) }
            }
            items.append(.lesson(entry.occurrence, status))
        }
        self.items = items

        if let current {
            focus = .current(current, endsAt: current.endTime)
        } else if let next {
            focus = .upcoming(next.0, startsIn: next.1)
        } else {
            focus = ordered.isEmpty ? .noClasses : .allDone
        }
    }
}

/// The time words of Inicio, as Colombia says them.
enum Clock {
    /// `"18:15"` as minutes after midnight, or nil when it is not a time.
    static func minutes(_ text: String) -> Int? {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }

    /// "40 minutos", "1 hora", "1 hora y 15 minutos", "2 horas".
    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        func unit(_ value: Int, _ one: String, _ many: String) -> String { value == 1 ? "1 \(one)" : "\(value) \(many)" }
        if hours == 0 { return unit(rest, "minuto", "minutos") }
        if rest == 0 { return unit(hours, "hora", "horas") }
        return "\(unit(hours, "hora", "horas")) y \(unit(rest, "minuto", "minutos"))"
    }
}
