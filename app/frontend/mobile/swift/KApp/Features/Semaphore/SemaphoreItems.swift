import Foundation

/// What a semáforo item is painted as: SINU's five statuses, with `PENDING` split into the two the
/// traffic light is named for. *Blocked* is not a status SINU has; it is a `PENDING` item missing
/// from `GET /api/semaphore/me/eligible`. `CourseStatus` is what the API says; this is what is drawn.
enum DrawnStatus: Equatable {
    case passed, inProgress
    /// `PENDING`, with every prerequisite passed: it can be taken next.
    case eligible
    /// `PENDING`, with a prerequisite still to pass.
    case blocked
    case failed
    /// *Aplazada*.
    case postponed
    /// A status this build does not know. Shown through `sinuStatus`, as the contract asks.
    case unknown

    /// Whether a plan may move it: only what is still ahead. Passed and current courses stay, and a
    /// failed one goes to the next period by itself (#232), so there is nothing to choose.
    var plannable: Bool { self != .passed && self != .inProgress && self != .failed }

    /// The status of `entry`, which is nil for an item SINU has no record of: the contract says
    /// those come back `PENDING`, and a slice that left one out means the same.
    init(entry: StudentProgressCourse?, eligible: Bool) {
        switch CourseStatus(rawStatus: entry?.status ?? "PENDING") {
        case .passed: self = .passed
        case .inProgress: self = .inProgress
        case .failed: self = .failed
        case .postponed: self = .postponed
        case .pending: self = eligible ? .eligible : .blocked
        case .unknown: self = .unknown
        }
    }
}

/// An elective chosen in a plan for a slot, and whether this semester's bank offers it.
struct ChosenElective: Equatable {
    let sinuCode: String
    let offered: Bool?
}

/// One item as drawn: the pensum's, with the student's status and the plan's position over it.
struct SemaphoreItem: Equatable {
    let course: PensumCourse
    let entry: StudentProgressCourse?
    let status: DrawnStatus
    /// The level it is drawn at: the plan's, or the pensum's when the plan did not move it.
    let level: Int
    /// The pensum's level when the plan moved it elsewhere, so the screen can say where from.
    let movedFrom: Int?
    let chosenElective: ChosenElective?
    /// The `#RRGGBB` of its knowledge area, which the screen paints on its edge.
    let areaColor: String?

    /// The code to show: the course that filled a slot, else the item's own. Never `pensumItemCode`.
    var displayCode: String? { entry?.resolvedSinuCode ?? course.sinuCode }

    /// The name to show: the course that filled a slot, else the item's own.
    var displayName: String { CourseName.shown(entry?.resolvedName ?? course.name) }
}

/// One semester of the grid.
struct SemaphoreLevel: Equatable {
    let level: Int
    let items: [SemaphoreItem]

    var credits: Int { items.reduce(0) { $0 + $1.course.credits } }
}

/// The furthest level semaphore 2.0 accepts in a placement: `plannedLevel` runs 1 to 12.
let maxPlannedLevel = 12

/// Where the student stands, by the rule the API enforces on plans (#253): `current` is the
/// highest pensum level with a course `IN_PROGRESS`; with none in progress, the level after the
/// highest one with a course `PASSED`, or 1 if nothing is passed. `next` is `current + 1` while a
/// course is in progress, or `current` itself when none is.
struct StudentPeriod: Equatable {
    let current: Int
    let next: Int
}

func studentPeriod(pensum: Pensum, semaphore: StudentSemaphore) -> StudentPeriod {
    var statuses: [String: String] = [:]
    for course in semaphore.courses { statuses[course.pensumItemCode] = course.status }
    func highest(_ status: String) -> Int? {
        pensum.courses.filter { statuses[$0.pensumItemCode] == status }.map(\.level).max()
    }
    if let inProgress = highest("IN_PROGRESS") { return StudentPeriod(current: inProgress, next: inProgress + 1) }
    let current = (highest("PASSED") ?? 0) + 1
    return StudentPeriod(current: current, next: current)
}

/// The semáforo as levels, out of the four things it is drawn from.
///
/// The pensum decides what is on it: an entry of `semaphore` for an item the pensum lacks is left
/// out, and an item with no entry is `PENDING`. Inside a level, items keep the pensum's order.
/// With a `plan`, an item it moved is drawn at its planned level, which can be past the last one of
/// the pensum. A failed course is drawn in the next period, with or without a plan: it must be
/// taken again then, and the API accepts no other level for it (#232, #253).
func buildSemaphore(
    pensum: Pensum,
    semaphore: StudentSemaphore,
    eligible: Set<String>,
    plan: AcademicPlan?
) -> [SemaphoreLevel] {
    var entries: [String: StudentProgressCourse] = [:]
    for entry in semaphore.courses { entries[entry.pensumItemCode] = entry }
    var placements: [String: Placement] = [:]
    for placement in plan?.placements ?? [] { placements[placement.pensumItemCode] = placement }
    var areaColors: [String: String] = [:]
    for area in pensum.areas { areaColors[area.code] = area.color }
    let repeatAt = min(studentPeriod(pensum: pensum, semaphore: semaphore).next, maxPlannedLevel)

    let items = pensum.courses.map { course -> SemaphoreItem in
        let entry = entries[course.pensumItemCode]
        let status = DrawnStatus(entry: entry, eligible: eligible.contains(course.pensumItemCode))
        // A plan moves only what is still ahead. A placement left on a course SINU has since
        // passed is ignored rather than drawing a passed course in a future semester.
        let placement = status.plannable ? placements[course.pensumItemCode] : nil
        let level = status == .failed ? repeatAt : (placement?.plannedLevel ?? course.level)
        return SemaphoreItem(
            course: course,
            entry: entry,
            status: status,
            level: level,
            movedFrom: level != course.level ? course.level : nil,
            chosenElective: placement?.electiveSinuCode.map { ChosenElective(sinuCode: $0, offered: placement?.electiveOffered) },
            areaColor: areaColors[course.area]
        )
    }
    let lastLevel = max(pensum.levels, items.map(\.level).max() ?? 0)
    guard lastLevel >= 1 else { return [] }
    return (1...lastLevel).map { level in
        SemaphoreLevel(level: level, items: items.filter { $0.level == level })
    }
}
