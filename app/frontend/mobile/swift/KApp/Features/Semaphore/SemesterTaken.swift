import Foundation

/// The semester, counted from the student's first one, in which each course is or will be taken
/// (#311). Only from what SINU gives, never guessed:
///
/// - a passed or current course: the position of its `period` among the student's own distinct
///   periods, so it counts the semesters actually studied, not the pensum's levels;
/// - a course ahead: the current position plus the distance from the current level to the level it
///   is drawn at (a plan's or the pensum's); a failed course is drawn in the next period, so it
///   gets the number of the semester in which it is repeated;
/// - a course left behind and not planned, or a past one with no `period`: no entry at all, which
///   the screen draws without a number and in a neutral colour.
///
/// `items` are the drawn items of `buildSemaphore`, whose `level` already carries the plan.
func semesterTaken(items: [SemaphoreItem], period: StudentPeriod) -> [String: Int] {
    let periods = studentPeriods(items)
    let now = currentSemesterNumber(items: items)

    var result: [String: Int] = [:]
    for item in items {
        let code = item.course.pensumItemCode
        switch item.status {
        case .passed, .inProgress:
            if let taken = item.entry?.period, let index = periods.firstIndex(of: taken) { result[code] = index + 1 }
        default:
            if let now, item.level >= period.current { result[code] = now + (item.level - period.current) }
        }
    }
    return result
}

private func studentPeriods(_ items: [SemaphoreItem]) -> [String] {
    Array(Set(items.compactMap { $0.entry?.period })).sorted()
}

/// Where "now" falls in the student's own count of semesters: the semester of the courses in
/// progress, or the next one when none is. Nil when a course is in progress but SINU gives it no
/// period, since then nothing ahead can be counted without guessing.
func currentSemesterNumber(items: [SemaphoreItem]) -> Int? {
    let periods = studentPeriods(items)
    let inProgress = items.filter { $0.status == .inProgress }
    if inProgress.isEmpty { return periods.count + 1 }
    guard let latest = inProgress.compactMap({ $0.entry?.period }).max(),
          let index = periods.firstIndex(of: latest) else { return nil }
    return index + 1
}

/// The number of the semester that is pensum `level` for a student at `period`, or nil if unknown.
func semesterOfLevel(items: [SemaphoreItem], period: StudentPeriod, level: Int) -> Int? {
    guard level >= period.current, let now = currentSemesterNumber(items: items) else { return nil }
    return now + (level - period.current)
}
