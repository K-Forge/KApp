import Foundation

/// The geometry of a day on a time axis (#313), apart from the screen so it can be tested.
///
/// A class is as tall as it is long, so a three-hour class looks three times a one-hour one and a
/// gap is visible. The axis runs from the first class of the week to the last, rounded out to whole
/// hours, not over 24 hours.
///
/// Two classes never overlap: SINU does not enrol a student in clashing ones. The side-by-side layout
/// is there for what can share a time with a class once it exists, a university event or a club
/// meeting, and is tested with plain entries; no sample or preview draws crossing classes.
struct TimeAxis: Equatable {
    /// First and last minute drawn, on the hour.
    let startMinute: Int
    let endMinute: Int

    /// A class placed on the axis. `top` and `height` are in minutes from `startMinute`: the screen
    /// multiplies them by its own scale. `column` of `columns` is its place among the entries it overlaps.
    struct Placement: Equatable {
        let occurrence: ClassOccurrence
        let top: Int
        let height: Int
        let column: Int
        let columns: Int
    }

    /// The axis that fits every class given, or nil when there are none.
    init?(classes: [ClassOccurrence]) {
        let times = classes.compactMap { occurrence -> (Int, Int)? in
            guard let start = Clock.minutes(occurrence.startTime), let end = Clock.minutes(occurrence.endTime), end > start
            else { return nil }
            return (start, end)
        }
        guard let first = times.map(\.0).min(), let last = times.map(\.1).max() else { return nil }
        startMinute = first / 60 * 60
        endMinute = (last + 59) / 60 * 60
    }

    var length: Int { endMinute - startMinute }

    /// The hours to label, from the first to the last.
    var hours: [Int] { stride(from: startMinute, through: endMinute, by: 60).map { $0 / 60 } }

    /// Minutes from the top of the axis, or nil when `minute` is outside it.
    func offset(ofMinute minute: Int) -> Int? {
        (startMinute...endMinute).contains(minute) ? minute - startMinute : nil
    }

    /// Where each of `classes` goes. An entry that overlaps another shares its row with it: they
    /// split the width, each keeping its own time. Classes that cannot be read are left out.
    func placements(of classes: [ClassOccurrence]) -> [Placement] {
        let timed = classes
            .compactMap { occurrence -> (ClassOccurrence, Int, Int)? in
                guard let start = Clock.minutes(occurrence.startTime), let end = Clock.minutes(occurrence.endTime), end > start
                else { return nil }
                return (occurrence, start, end)
            }
            .sorted { ($0.1, $0.2) < ($1.1, $1.2) }

        // A cluster is a run of classes each overlapping the one before it, directly or through another.
        var result: [Placement] = []
        var cluster: [(ClassOccurrence, Int, Int, Int)] = []
        var clusterEnd = Int.min
        var columnEnds: [Int] = []

        func flush() {
            let columns = max(columnEnds.count, 1)
            result += cluster.map {
                Placement(occurrence: $0.0, top: $0.1 - startMinute, height: $0.2 - $0.1, column: $0.3, columns: columns)
            }
            cluster = []
            columnEnds = []
        }

        for (occurrence, start, end) in timed {
            if start >= clusterEnd { flush() }
            // The first column that is free by the time this one starts.
            let column = columnEnds.firstIndex { $0 <= start } ?? columnEnds.count
            if column == columnEnds.count { columnEnds.append(end) } else { columnEnds[column] = end }
            cluster.append((occurrence, start, end, column))
            clusterEnd = max(clusterEnd == Int.min ? end : clusterEnd, end)
        }
        flush()
        return result
    }

    /// Where the days shown open, in minutes from the top of the axis.
    ///
    /// - None of them has classes: the top, where "Sin clases este día." is written, never the line of
    ///   now further down, which would leave an empty grid on screen.
    /// - Today is among them and now is on the axis: now, or the start of the class going on, so that it
    ///   is not cut at the top.
    /// - Otherwise the first class of any of them.
    ///
    /// `nowMinute` is nil when none of the days shown is today.
    func openingOffset(classesPerDay: [[ClassOccurrence]], nowMinute: Int?) -> Int {
        let starts = classesPerDay.flatMap { $0 }.compactMap { Clock.minutes($0.startTime) }
        guard let first = starts.min() else { return 0 }
        if let nowMinute, let offset = offset(ofMinute: nowMinute) {
            let going = classesPerDay.flatMap { $0 }.compactMap { occurrence -> Int? in
                guard let start = Clock.minutes(occurrence.startTime), let end = Clock.minutes(occurrence.endTime),
                      (start..<end).contains(nowMinute) else { return nil }
                return start
            }.min()
            return going.map { $0 - startMinute } ?? offset
        }
        return max(first - startMinute, 0)
    }
}
