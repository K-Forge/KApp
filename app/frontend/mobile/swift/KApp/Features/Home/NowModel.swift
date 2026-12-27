import Foundation

/// Something on campus that is not a class: a fair, a club meeting. Nothing reads events yet; the model takes them as
/// input so that the day one source exists the rules are already there, and until then the list is empty and Inicio
/// says nothing about events (#496).
struct NowEvent: Equatable {
    let name: String
    /// Minutes after midnight.
    let startMinute: Int
    let endMinute: Int
    let place: String?
}

/// Inicio's one question, "what now?", answered from what has been read and nothing else (#496).
///
/// Pure arithmetic over the timetable and an injected clock, so it is tested without a screen and never reads the
/// device's time. It says only what it knows:
/// - A timetable never read, still loading, failed, or read on another day, is `.unknown`: not "no classes".
/// - "No classes" is said only when the week was read and that day is empty.
/// - Two classes never overlap (SINU forbids it), but an event may coincide with a class: it is reported beside the
///   class, never instead of it.
/// - "Done for today" needs every class of the day to have a readable time: one that cannot be read may still be
///   ahead, so then it is `.unknown`. For the same reason, the "next" class of `free`, `startingSoon`, `inClass` and
///   `inEvent` is the next one *among those with a readable time*: an unreadable one could come before it.
/// - A class is under way from its first minute and over at its last: at 10:00 a class that ends at 10:00 is done.
enum NowState: Equatable {
    /// Nothing is known about today: say nothing, or say that it is unknown.
    case unknown
    /// A class is under way.
    /// `next` is the next class that starts after now, to say "después, Redes II en el 612".
    case inClass(ClassOccurrence, minutesLeft: Int, progress: Double, event: NowEvent?, next: ClassOccurrence?)
    /// A class starts within `NowModel.soonWindow` minutes. `leaveIn` is how long until it is time to walk, and is
    /// known only when the walk to its room was read; 0 means "leave now". Nil means the walk is not known.
    case startingSoon(ClassOccurrence, startsIn: Int, leaveIn: Int?, walkMinutes: Int?, progress: Double, event: NowEvent?)
    /// An event is on and no class is: free time with something to do.
    /// `next` keeps the next class in view: an event never hides what matters most.
    case inEvent(NowEvent, minutesLeft: Int, progress: Double, next: ClassOccurrence?)
    /// Free until `next` starts, `freeMinutes` from now.
    case free(next: ClassOccurrence, freeMinutes: Int)
    /// Every class of today is over.
    case doneForToday(next: UpcomingDay?)
    /// The week was read and today has no classes.
    case noClassesToday(next: UpcomingDay?)
}

enum NowModel {
    /// How far ahead a class turns the question into "when do I leave?".
    static let soonWindow = 30

    /// - `weeks`: what Inicio read, or nil when nothing was.
    /// - `now`: the clock, injected. Never `Date()`.
    /// - `events`: today's events that were read, empty when none were.
    /// - `walk`: minutes on foot to a class's room, when the map answered; nil when it did not.
    static func state(
        weeks: HomeWeeks?,
        now: Date,
        calendar: ScheduleCalendar,
        events: [NowEvent] = [],
        walk: (ClassOccurrence) -> Int? = { _ in nil }
    ) -> NowState {
        // What was read on another day says nothing about this one, and that includes the minute after midnight.
        guard let weeks, calendar.isSameDay(weeks.readAt, now),
              let classes = weeks.classes(on: now, calendar: calendar)
        else { return .unknown }

        let minute = minuteOfDay(now, calendar)
        // A class whose times cannot be read is left out: it is not invented a time.
        let timed = classes.compactMap { occurrence -> (ClassOccurrence, Int, Int)? in
            guard let start = Clock.minutes(occurrence.startTime), let end = Clock.minutes(occurrence.endTime), end > start else { return nil }
            return (occurrence, start, end)
        }.sorted { ($0.1, $0.2) < ($1.1, $1.2) }
        let onNow = events.filter { minute >= $0.startMinute && minute < $0.endMinute }.min { $0.startMinute < $1.startMinute }

        let next = timed.first { $0.1 > minute }
        if let current = timed.first(where: { minute >= $0.1 && minute < $0.2 }) {
            return .inClass(
                current.0, minutesLeft: current.2 - minute,
                progress: Double(minute - current.1) / Double(current.2 - current.1), event: onNow, next: next?.0
            )
        }
        if let next, next.1 - minute <= soonWindow {
            let walkMinutes = walk(next.0)
            let startsIn = next.1 - minute
            return .startingSoon(
                next.0, startsIn: startsIn, leaveIn: walkMinutes.map { max(startsIn - $0, 0) }, walkMinutes: walkMinutes,
                progress: 1 - Double(startsIn) / Double(soonWindow), event: onNow
            )
        }
        if let onNow {
            return .inEvent(
                onNow, minutesLeft: onNow.endMinute - minute,
                progress: Double(minute - onNow.startMinute) / Double(onNow.endMinute - onNow.startMinute), next: next?.0
            )
        }
        if let next { return .free(next: next.0, freeMinutes: next.1 - minute) }
        let following = weeks.upcoming(after: now, calendar: calendar)
        if classes.isEmpty { return .noClassesToday(next: following) }
        // "Done" says every class is over: with one whose time cannot be read, that is not known.
        return timed.count < classes.count ? .unknown : .doneForToday(next: following)
    }

    private static func minuteOfDay(_ date: Date, _ calendar: ScheduleCalendar) -> Int {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
