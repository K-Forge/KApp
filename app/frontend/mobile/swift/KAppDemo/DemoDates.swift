import Foundation

/// The dates of the lost-and-found examples, brought to the demo's day. The examples were captured in
/// late December 2026 and the demo lives in September, so left as they are, objects would be found three
/// months after "today". They move a whole number of days, the same for every date, so the distances
/// between them stay and the most recent lands on the demo's day or the one before, never after it.
/// Android's files are not touched: the shift is applied to the answer.
enum DemoDates {

    /// Whole days to add so that the newest date in `texts` is not after `now` and is less than a day before it.
    static func days(newestIn texts: [Data], now: Date) -> Int {
        let newest = texts.flatMap { instants(in: (try? JSONSerialization.jsonObject(with: $0)) as Any) }.max()
        guard let newest else { return 0 }
        return Int((now.timeIntervalSince(newest) / 86_400).rounded(.down))
    }

    /// `data` with every timestamp (`2026-12-22T10:11:30Z`) and every date (`2026-12-22`) `days` later.
    static func shifted(_ data: Data, byDays days: Int) -> Data {
        guard days != 0, let json = try? JSONSerialization.jsonObject(with: data) else { return data }
        let moved = move(json, days)
        return (try? JSONSerialization.data(withJSONObject: moved, options: [.sortedKeys, .fragmentsAllowed])) ?? data
    }

    // MARK: Walking the JSON

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private static func instants(in json: Any) -> [Date] {
        switch json {
        case let object as [String: Any]: return object.values.flatMap(instants(in:))
        case let array as [Any]: return array.flatMap(instants(in:))
        case let text as String: return instant(text).map { [$0] } ?? []
        default: return []
        }
    }

    private static func move(_ json: Any, _ days: Int) -> Any {
        switch json {
        case let object as [String: Any]: return object.mapValues { move($0, days) }
        case let array as [Any]: return array.map { move($0, days) }
        case let text as String: return moved(text, days) ?? text
        default: return json
        }
    }

    /// A timestamp or a date, as the moment it starts at, or nil for any other text.
    private static func instant(_ text: String) -> Date? {
        if text.count == 10 { return day(text) }
        return text.hasSuffix("Z") && text.count == 20 ? ISO8601DateFormatter().date(from: text) : nil
    }

    private static func moved(_ text: String, _ days: Int) -> String? {
        guard let date = instant(text), let later = calendar.date(byAdding: .day, value: days, to: date) else { return nil }
        if text.count == 10 {
            let parts = calendar.dateComponents([.year, .month, .day], from: later)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
        return ISO8601DateFormatter().string(from: later)
    }

    private static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, text.split(separator: "-").map(\.count) == [4, 2, 2] else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
