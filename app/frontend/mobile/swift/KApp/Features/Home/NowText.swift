import Foundation

/// What the top bar's K says about `NowState`, in words (#496). Pure, so the seven states are tested without a screen.
///
/// Only what the model knows is written: no event or notice is made up, and the walk is mentioned only when the map
/// answered. Times are 24-hour, as everywhere else in the app.
struct NowText: Equatable {
    /// The sheet's big line: "Te quedan 40 minutos".
    let headline: String
    /// What the K's label says next to it, short: "Termina 20:30".
    let short: String
    /// The class or event. What goes with it goes on its own line, never after a comma.
    let subject: String?
    /// "Salón 612 · Edificio Central".
    let place: String?
    /// The class that "Ver clase y cómo llegar" opens; nil when there is none to open.
    let target: ClassOccurrence?
    /// The ring around the K, 0...1; nil when nothing is under way.
    let progress: Double?
    /// What follows, a line for each thing, when a class does.
    let after: String?
    /// Whether the state carries an event, which the sheet then does not deny knowing about.
    var hasEvent = false
    /// It is time to go, or nearly: the way there is offered.
    var goes = false
    /// When the class that is coming starts.
    var time: String?
    /// "4 min a pie", when the map said how long.
    var walk: String?

    static let unknownHeadline = "Todavía no sabemos qué pasa ahora"

    /// - `placeOf`: how a class's room reads, with the map's name when it arrived.
    static func make(_ state: NowState, now: Date, calendar: ScheduleCalendar, placeOf: (ClassOccurrence) -> String) -> NowText {
        func hour(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }
        func hour(_ text: String) -> String { Clock.minutes(text).map(hour) ?? text }
        func after(_ next: ClassOccurrence?) -> String? {
            next.map { "Después: \(CourseName.shown($0.courseName))\n\(hour($0.startTime)) · \(placeOf($0))" }
        }
        switch state {
        case .unknown:
            return NowText(headline: unknownHeadline, short: "Sin datos", subject: nil, place: nil, target: nil, progress: nil, after: nil)

        case .inClass(let lesson, let left, let progress, let event, let next):
            return NowText(
                headline: remaining(left), short: "Termina \(hour(lesson.endTime))",
                subject: CourseName.shown(lesson.courseName), place: placeOf(lesson), target: lesson, progress: progress,
                after: [event.map { "Ahora: \($0.name)\nHasta las \(hour($0.endMinute))" }, after(next)].compactMap { $0 }.joined(separator: "\n").nilIfEmpty,
                hasEvent: event != nil
            )

        case .startingSoon(let lesson, let startsIn, let leaveIn, let walk, let progress, let event):
            let headline: String
            let short: String
            switch leaveIn {
            case .none: (headline, short) = ("Empieza en \(Clock.duration(startsIn))", "En \(BarShort.duration(startsIn))")
            case .some(0): (headline, short) = ("Sal ya", "Sal ya")
            case .some(let minutes): (headline, short) = ("Sal en \(Clock.duration(minutes))", "Sal en \(BarShort.duration(minutes))")
            }
            return NowText(
                headline: headline, short: short, subject: CourseName.shown(lesson.courseName),
                place: placeOf(lesson), target: lesson, progress: progress,
                after: event.map { "Ahora: \($0.name)\nHasta las \(hour($0.endMinute))" }, hasEvent: event != nil,
                goes: true, time: hour(lesson.startTime), walk: walk.map { "\($0) min a pie" }
            )

        case .inEvent(let event, _, let progress, let next):
            return NowText(
                headline: event.name, short: event.name, subject: "Hasta las \(hour(event.endMinute))",
                place: event.place, target: nil, progress: progress, after: after(next), hasEvent: true
            )

        case .free(let next, let minutes):
            return NowText(
                headline: "Libre hasta las \(hour(next.startTime))", short: "Libre \(BarShort.duration(minutes))",
                subject: "Después: \(CourseName.shown(next.courseName))", place: placeOf(next), target: next, progress: nil, after: nil
            )

        case .doneForToday(let next):
            return NowText(headline: "Listo por hoy", short: "Listo por hoy", subject: tomorrow(next, now, calendar, hour), place: nil, target: nil, progress: nil, after: nil)

        case .noClassesToday(let next):
            return NowText(headline: "Hoy no tienes clases", short: "Sin clases hoy", subject: tomorrow(next, now, calendar, hour), place: nil, target: nil, progress: nil, after: nil)
        }
    }

    /// "Te queda 1 minuto" and "Te queda 1 hora"; with anything else, "Te quedan".
    private static func remaining(_ minutes: Int) -> String {
        "Te \(minutes == 1 || minutes == 60 ? "queda" : "quedan") \(Clock.duration(minutes))"
    }

    /// "Mañana · 07:00" over the class, or the day's name when it is not tomorrow; nil when nothing was read for it.
    private static func tomorrow(_ next: UpcomingDay?, _ now: Date, _ calendar: ScheduleCalendar, _ hour: (String) -> String) -> String? {
        guard let next, let first = next.classes.min(by: { (Clock.minutes($0.startTime) ?? .max) < (Clock.minutes($1.startTime) ?? .max) })
        else { return nil }
        let today = calendar.calendar.startOfDay(for: now)
        let day = calendar.isSameDay(next.date, calendar.adding(days: 1, to: today))
            ? "Mañana"
            : "\(ScheduleText.weekdays[calendar.weekdayIndex(next.date)]) \(calendar.dayOfMonth(next.date))"
        return "\(day) · \(hour(first.startTime))\n\(CourseName.shown(first.courseName))"
    }
}

/// "25 min", "1 h", "1 h 15 min": the short form the K's label and the bar's capsule share.
enum BarShort {
    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
