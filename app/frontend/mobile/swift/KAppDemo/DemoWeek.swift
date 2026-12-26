import Foundation

/// `GET /api/schedule/me/week` for any week. The example is one week, but a timetable repeats: the
/// classes sit on weekdays, so the week asked for gets the same classes under its own dates. Answering
/// every request with the example's own dates would put the classes of 21 September under other days.
enum DemoWeek {

    /// `example` (the week's file) re-dated to the Monday-to-Sunday week that `date` (`YYYY-MM-DD`) falls
    /// in, or nil when `date` is not a date or the file is not a week.
    static func answer(example: Data, containing date: String?) -> Data? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC")!
        gregorian.firstWeekday = 2
        let parts = date?.split(separator: "-").compactMap { Int($0) } ?? []
        guard parts.count == 3, let day = gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              var week = (try? JSONSerialization.jsonObject(with: example)) as? [String: Any],
              let monday = gregorian.dateInterval(of: .weekOfYear, for: day)?.start,
              let sunday = gregorian.date(byAdding: .day, value: 6, to: monday) else { return nil }
        week["weekStart"] = text(monday, gregorian)
        week["weekEnd"] = text(sunday, gregorian)
        return try? JSONSerialization.data(withJSONObject: week, options: [.sortedKeys])
    }

    private static func text(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
