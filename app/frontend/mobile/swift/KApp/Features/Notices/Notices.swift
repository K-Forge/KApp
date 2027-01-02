import Foundation
import Observation

/// Something to know or to do, maybe before a date. Nothing in the university publishes these to the app yet, so they
/// come from a source that can be replaced; the normal app has none and says there are no notices.
struct Notice: Identifiable, Equatable {
    let id: String
    let title: String
    let text: String
    /// Who published it.
    let publisher: String
    /// For the list only; the detail does not say it.
    var category = ""
    /// An SF Symbol for the list.
    var symbol = "megaphone"
    let published: Date
    /// The last day to do it, when it has one.
    var deadline: Date?
    /// Where it was first published.
    var link: URL?
}

protocol NoticesSource {
    func notices() async throws -> [Notice]
}

/// The three parts of the panel.
struct NoticeSections: Equatable {
    var dueSoon: [Notice] = []
    var recent: [Notice] = []
    var past: [Notice] = []

    var isEmpty: Bool { dueSoon.isEmpty && recent.isEmpty && past.isEmpty }
}

/// The notices of one account, as they were last read, and which of them the person marked as read.
@Observable
@MainActor
final class NoticesModel {
    private(set) var notices: [Notice] = []
    /// Only the button marks a notice: opening it does not.
    private(set) var read: Set<String>
    /// The days from today each reminder was set to, by notice, as the moment it will ring.
    private(set) var reminders: [String: Date]

    private let source: NoticesSource?
    private let defaults: UserDefaults
    private let key: String
    private let reminding: NoticeReminding
    let calendar: ScheduleCalendar

    /// A reminder is at most this many days away.
    static let remindDays = 7
    /// The hour of the day it rings.
    static let remindHour = 9

    /// A deadline this many days away, or less, is due soon.
    static let soonDays = 7

    init(source: NoticesSource?, account: String, defaults: UserDefaults = .standard, calendar: ScheduleCalendar = ScheduleCalendar(), reminding: NoticeReminding = PhoneReminders()) {
        self.source = source
        self.defaults = defaults
        self.calendar = calendar
        key = "kapp.notices.read.\(account)"
        read = Set(defaults.stringArray(forKey: key) ?? [])
        self.reminding = reminding
        reminders = defaults.dictionary(forKey: "\(key).reminders") as? [String: Date] ?? [:]
    }

    /// A read that fails leaves what was there.
    func load() async {
        guard let source, let loaded = try? await source.notices() else { return }
        notices = loaded
    }

    /// What is still worth reading and was not marked: a notice past its date is not counted.
    func unread(at now: Date) -> Int {
        notices.filter { !read.contains($0.id) && !isPast($0, at: now) }.count
    }

    func setRead(_ id: String, _ isRead: Bool) {
        if isRead { read.insert(id) } else { read.remove(id) }
        defaults.set(read.sorted(), forKey: key)
    }

    /// Whole days from today to the deadline; 0 is today.
    func daysLeft(_ notice: Notice, at now: Date) -> Int? {
        guard let deadline = notice.deadline else { return nil }
        let start = calendar.calendar.startOfDay(for: now)
        let end = calendar.calendar.startOfDay(for: deadline)
        return calendar.calendar.dateComponents([.day], from: start, to: end).day
    }

    /// The days from today a reminder can be set to: one to seven, never past the deadline.
    func remindOptions(_ notice: Notice, at now: Date) -> [Int] {
        let last = min(Self.remindDays, daysLeft(notice, at: now) ?? Self.remindDays)
        return last >= 1 ? Array(1...last) : []
    }

    /// The reminder still to ring, in days from today; nil without one.
    func reminderDays(_ id: String, at now: Date) -> Int? {
        guard let date = reminders[id], date > now else { return nil }
        let today = calendar.calendar.startOfDay(for: now)
        return calendar.calendar.dateComponents([.day], from: today, to: calendar.calendar.startOfDay(for: date)).day
    }

    /// False when the phone would not take it.
    @discardableResult
    func remind(_ notice: Notice, inDays days: Int, at now: Date) async -> Bool {
        let today = calendar.calendar.startOfDay(for: now)
        guard let day = calendar.calendar.date(byAdding: .day, value: days, to: today),
              let moment = calendar.calendar.date(bySettingHour: Self.remindHour, minute: 0, second: 0, of: day) else { return false }
        let parts = calendar.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: moment)
        guard await reminding.schedule(id: notice.id, title: notice.title, at: parts) else { return false }
        reminders[notice.id] = moment
        defaults.set(reminders, forKey: "\(key).reminders")
        return true
    }

    func removeReminder(_ id: String) {
        reminding.cancel(id: id)
        reminders[id] = nil
        defaults.set(reminders, forKey: "\(key).reminders")
    }

    /// `query` looks in every notice, the past ones too, with or without accents.
    func sections(at now: Date, query: String = "") -> NoticeSections {
        let wanted = Self.fold(query.trimmingCharacters(in: .whitespaces))
        var result = NoticeSections()
        for notice in notices.sorted(by: { ($0.published, $0.id) > ($1.published, $1.id) }) {
            if !wanted.isEmpty, !Self.fold("\(notice.title) \(notice.text) \(notice.publisher) \(notice.category)").contains(wanted) { continue }
            if isPast(notice, at: now) {
                result.past.append(notice)
            } else if let days = daysLeft(notice, at: now), days <= Self.soonDays {
                result.dueSoon.append(notice)
            } else {
                result.recent.append(notice)
            }
        }
        result.dueSoon.sort { ($0.deadline ?? now) < ($1.deadline ?? now) }
        result.past.sort { ($0.deadline ?? now) > ($1.deadline ?? now) }
        return result
    }

    private func isPast(_ notice: Notice, at now: Date) -> Bool {
        (daysLeft(notice, at: now) ?? 0) < 0
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CO"))
    }
}
