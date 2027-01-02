import Foundation
import Observation

/// Something to be at: a place and a time. Nothing in the university publishes these yet, so they come from a source
/// that can be replaced; the normal app has none and says there are no events.
struct CampusEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let starts: Date
    /// Only to know when to stop calling it live: it is never shown, events do not end on the dot.
    let ends: Date
    /// "Plazoleta", "Aula 405".
    let place: String
    var buildingName: String?
    var buildingCode: String?
    /// The room on the map, when the event is in one.
    var target: SpaceTarget?
    /// How many fit. A fact about the event: the app reserves nothing.
    var capacity: Int?
    var detail = ""
}

protocol CampusEventsSource {
    func events() async throws -> [CampusEvent]
}

/// The events of one account, as they were last read, and which of them went to the phone's calendar.
@Observable
@MainActor
final class EventsModel {
    private(set) var events: [CampusEvent] = []
    /// The events saved to the calendar from this phone. Not an attendance: nobody is told.
    private(set) var added: Set<String>

    private let source: CampusEventsSource?
    private let defaults: UserDefaults
    private let key: String
    let calendar: ScheduleCalendar

    init(source: CampusEventsSource?, account: String, defaults: UserDefaults = .standard, calendar: ScheduleCalendar = ScheduleCalendar()) {
        self.source = source
        self.defaults = defaults
        self.calendar = calendar
        key = "kapp.events.added.\(account)"
        added = Set(defaults.stringArray(forKey: key) ?? [])
    }

    /// This build has somewhere to read events from.
    var isConnected: Bool { source != nil }

    /// A read that fails leaves what was there.
    func load() async {
        guard let source, let read = try? await source.events() else { return }
        events = read.sorted { ($0.starts, $0.id) < ($1.starts, $1.id) }
    }

    func live(at now: Date) -> [CampusEvent] {
        events.filter { $0.starts <= now && now < $0.ends }
    }

    func upcoming(after now: Date, limit: Int = 3) -> [CampusEvent] {
        Array(events.filter { $0.starts > now }.prefix(limit))
    }

    /// Today's events as Inicio's model reads them, in minutes of the day.
    func today(at now: Date) -> [NowEvent] {
        events.filter { calendar.isSameDay($0.starts, now) }.map { event in
            NowEvent(
                name: event.title, startMinute: minute(event.starts),
                endMinute: calendar.isSameDay(event.ends, now) ? minute(event.ends) : 24 * 60, place: event.place
            )
        }
    }

    func markAdded(_ id: String) {
        added.insert(id)
        defaults.set(added.sorted(), forKey: key)
    }

    private func minute(_ date: Date) -> Int {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

/// Where an event of today falls on the classes.
enum EventOverlap {
    struct Clash: Equatable {
        let start: Int
        let end: Int
        let name: String
        let time: String
    }

    static func clashes(_ event: NowEvent, with lessons: [ClassOccurrence]) -> [Clash] {
        lessons.compactMap { lesson in
            guard let from = Clock.minutes(lesson.startTime), let to = Clock.minutes(lesson.endTime) else { return nil }
            let start = max(from, event.startMinute), end = min(to, event.endMinute)
            guard start < end else { return nil }
            return Clash(start: start, end: end, name: CourseName.shown(lesson.courseName), time: lesson.startTime)
        }
    }

    static func text(_ event: NowEvent, with lessons: [ClassOccurrence]) -> String {
        let all = clashes(event, with: lessons)
        guard !all.isEmpty else { return "\(event.name) no se cruza con tus clases." }
        let names = all.map { "\($0.name) (\($0.time))" }.joined(separator: " y ")
        return "\(event.name) se cruza con \(names)."
    }
}

/// An event's day and time in words.
struct EventText {
    let calendar: ScheduleCalendar

    private static let months = ["ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC"]

    func month(_ date: Date) -> String { Self.months[calendar.calendar.component(.month, from: date) - 1] }
    func day(_ date: Date) -> Int { calendar.dayOfMonth(date) }
    func weekday(_ date: Date) -> String { ScheduleText.weekdays[calendar.weekdayIndex(date)] }

    func time(_ date: Date) -> String {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// "Jue 12:00 · Aula 405".
    func line(_ event: CampusEvent) -> String {
        "\(weekday(event.starts).prefix(3)) \(time(event.starts)) · \(event.place)"
    }
}
