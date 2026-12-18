import Foundation

/// The calendar arithmetic of Horario, apart from the screen so it can be tested.
///
/// Weeks run Monday to Sunday, as the contract runs them. Dates travel as `YYYY-MM-DD`, with no
/// time and no zone, so they are read and written in `calendar`'s own zone and never shifted.
struct ScheduleCalendar {
    let calendar: Calendar

    init(timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        self.calendar = calendar
    }

    /// `"2026-09-21"` as that day at its start, or nil when it is not a date.
    func date(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, text.count == 10 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// The date as the contract writes it.
    func text(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// 0 for Monday, 6 for Sunday.
    func weekdayIndex(_ date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    func startOfWeek(_ date: Date) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: -weekdayIndex(start), to: start) ?? start
    }

    func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    func adding(days: Int = 0, weeks: Int = 0, months: Int = 0, to date: Date) -> Date {
        var parts = DateComponents()
        parts.day = days + weeks * 7
        parts.month = months
        return calendar.date(byAdding: parts, to: date) ?? date
    }

    func dayOfMonth(_ date: Date) -> Int { calendar.component(.day, from: date) }

    func isSameDay(_ a: Date, _ b: Date) -> Bool { calendar.isDate(a, inSameDayAs: b) }

    /// The month as rows of seven days, Monday first. A day outside the month is nil, so a month
    /// that starts on a Sunday or runs to six rows lays out like any other.
    func monthGrid(_ month: Date) -> [[Date?]] {
        let first = startOfMonth(month)
        let length = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        var cells: [Date?] = Array(repeating: nil, count: weekdayIndex(first))
        cells += (0..<length).map { calendar.date(byAdding: .day, value: $0, to: first) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    /// How many classes each day of `month` has, out of the whole timetable rather than four or
    /// five calls for the week. The rule is the contract's: a meeting happens on a date that falls
    /// on its `dayOfWeek` and inside one of its `periods`, both ends inclusive. Days with none are
    /// left out.
    func classesPerDay(_ schedule: Schedule, in month: Date) -> [Date: Int] {
        let days = monthGrid(month).joined().compactMap { $0 }
        var counts: [Date: Int] = [:]
        for meeting in schedule.sections.flatMap(\.meetings) {
            guard let weekday = WeekAgenda.dayKeys.firstIndex(of: meeting.dayOfWeek) else { continue }
            let ranges = meeting.periods.compactMap { period -> ClosedRange<Date>? in
                guard let from = date(period.from), let to = date(period.to), from <= to else { return nil }
                return from...to
            }
            for day in days where weekdayIndex(day) == weekday && ranges.contains(where: { $0.contains(day) }) {
                counts[day, default: 0] += 1
            }
        }
        return counts
    }
}
