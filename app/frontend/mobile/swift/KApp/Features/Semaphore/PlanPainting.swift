import Foundation

/// What tapping a course with a semester chosen in Planear does (#311).
enum PaintOutcome: Equatable {
    /// It already is in that semester: nothing to write.
    case same
    /// A course that is passed, in progress or failed does not move; the app says why.
    case refused(DrawnStatus)
    /// One write: the course goes to pensum level `level`.
    case place(Int)
}

/// What painting `item` with pensum level `level` means. Only what is still ahead moves.
func paintOutcome(item: SemaphoreItem, level: Int) -> PaintOutcome {
    if !item.status.plannable { return .refused(item.status) }
    if item.level == level { return .same }
    return .place(level)
}

/// The lines a plan leaves in the wrong order: a course taken before, or in the same semester as,
/// a prerequisite that is not passed yet. It warns, and the server's rules decide.
///
/// Only a link where the student moved one end counts, so the pensum as published never warns by
/// itself. A passed prerequisite is never wrong. One in progress is at the student's current
/// level, whatever level the pensum gives it. Levels are the ones drawn, plan included.
func orderWarnings(items: [SemaphoreItem], links: [CanvasLink], period: StudentPeriod) -> [CanvasLink] {
    var byCode: [String: SemaphoreItem] = [:]
    for item in items { byCode[item.course.pensumItemCode] = item }
    func moved(_ item: SemaphoreItem) -> Bool { item.status.plannable && item.movedFrom != nil }
    return links.filter { link in
        guard let first = byCode[link.from], let then = byCode[link.to] else { return false }
        let firstLevel: Int
        switch first.status {
        case .passed: return false
        case .inProgress: firstLevel = period.current
        default: firstLevel = first.level
        }
        return then.status.plannable && (moved(first) || moved(then)) && firstLevel >= then.level
    }
}

/// What to tell after a course was placed, if the placement left a line in the wrong order.
enum OrderNotice: Equatable {
    /// `first` has to come before the course just placed.
    case goesFirst(SemaphoreItem)
    /// The course just placed is a prerequisite of `dependent`, which now comes before it.
    case tooEarly(dependent: SemaphoreItem)
}

func orderNotice(code: String, items: [SemaphoreItem], warnings: [CanvasLink]) -> OrderNotice? {
    var byCode: [String: SemaphoreItem] = [:]
    for item in items { byCode[item.course.pensumItemCode] = item }
    if let link = warnings.first(where: { $0.to == code }), let first = byCode[link.from] { return .goesFirst(first) }
    if let link = warnings.first(where: { $0.from == code }), let dependent = byCode[link.to] { return .tooEarly(dependent: dependent) }
    return nil
}

/// The levels a plan can put a course at (issue #176): the pensum's, and one after the furthest
/// level already used, so a plan can stretch past the nominal length one semester at a time, up to
/// `maxPlannedLevel`.
func plannableLevels(pensumLevels: Int, plan: AcademicPlan?) -> ClosedRange<Int> {
    let furthest = max(pensumLevels, plan?.placements.map(\.plannedLevel).max() ?? 0)
    return 1...min(maxPlannedLevel, furthest + 1)
}

/// The levels `status` may be moved to in `plan`, for a student at `currentLevel`. Nothing goes
/// into a semester that has already finished, and nothing that is not plannable is offered any.
func allowedLevels(status: DrawnStatus, currentLevel: Int, pensumLevels: Int, plan: AcademicPlan?) -> [Int] {
    guard status.plannable else { return [] }
    return plannableLevels(pensumLevels: pensumLevels, plan: plan).filter { $0 >= currentLevel }
}

/// A semester the palette offers: its pensum level, the number it is for the student, and the credits
/// it holds right now, the plan's moves included.
struct PaletteEntry: Equatable, Identifiable {
    let level: Int
    let semester: Int?
    let credits: Int

    var id: Int { level }
}

/// The semesters to paint with: from the student's next one to the one after the furthest the plan
/// uses, each with its live credits. `items` are the drawn ones, so the credits follow the plan.
func planPalette(items: [SemaphoreItem], period: StudentPeriod, pensumLevels: Int, plan: AcademicPlan?) -> [PaletteEntry] {
    let range = plannableLevels(pensumLevels: pensumLevels, plan: plan)
    let first = max(period.next, range.lowerBound)
    guard first <= range.upperBound else { return [] }
    return (first...range.upperBound).map { level in
        PaletteEntry(
            level: level, semester: semesterOfLevel(items: items, period: period, level: level),
            credits: items.filter { $0.level == level }.reduce(0) { $0 + $1.course.credits }
        )
    }
}
