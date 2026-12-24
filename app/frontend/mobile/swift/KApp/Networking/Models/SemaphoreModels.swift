import Foundation

// Shapes from docs/api/semaphore.openapi.yaml, 2.0.2, as far as the app reads them. Two rules run
// through all of them: every item is addressed by `pensumItemCode`, which is never shown, and the
// code a person sees is `sinuCode`, or the name where it is null.

/// `Pensum`: the whole degree plan the semáforo is drawn from.
struct Pensum: Decodable, Equatable {
    let pensumCode: String
    let programCode: String
    let programName: String
    let totalCredits: Int
    /// The number of levels (semesters) the plan spans: the columns.
    let levels: Int
    let areas: [PensumArea]
    let courses: [PensumCourse]
}

/// `PensumArea`: a knowledge area. `color` tints its items, as `#RRGGBB`.
struct PensumArea: Decodable, Equatable {
    let code: String
    let name: String
    let color: String
    let credits: Int
}

/// `PensumCourse`: a fixed course or an elective slot.
struct PensumCourse: Decodable, Equatable, Identifiable {
    let pensumItemCode: String
    let sinuCode: String?
    let name: String
    let level: Int
    let credits: Int
    /// A number, not an integer: items of the published plans carry a half.
    let weeklyHours: Double
    let totalHours: Int
    let area: String
    let isElectiveSlot: Bool
    /// The `pensumItemCode`s that must all be passed first.
    let prerequisites: [String]

    var id: String { pensumItemCode }
}

/// `StudentSemaphore`: the student's semáforo as SINU has it. `source` is `SINU`, or `TEST` while
/// the university has not opened SINU, and then the app says the data is not real.
struct StudentSemaphore: Decodable, Equatable {
    let programCode: String
    let pensumCode: String
    let currentLevel: Int
    let source: String
    let readAt: String
    let courses: [StudentProgressCourse]

    var isTest: Bool { source == "TEST" }
}

/// `StudentProgressCourse`: one item's status.
///
/// `status` stays the string the API sends, so a value this build does not know, which the
/// contract expects SINU to have some of, shows through `sinuStatus` instead of failing the whole
/// semáforo. `CourseStatus(rawStatus:)` reads it.
struct StudentProgressCourse: Decodable, Equatable {
    let pensumItemCode: String
    let status: String
    let sinuStatus: String?
    /// `"20262"`: the year and the semester. Nil when not taken yet.
    let period: String?
    /// `0...50`, read-only, nil unless SINU gives it.
    let grade: Int?
    /// For an elective slot, the course that filled it.
    let resolvedSinuCode: String?
    let resolvedName: String?
}

/// What a status is, as far as this build knows. Anything else is `.unknown` and counts as not
/// passed, like `POSTPONED` does until the university says how SINU uses it.
enum CourseStatus: Equatable {
    case passed, inProgress, pending, failed, postponed, unknown

    init(rawStatus: String) {
        switch rawStatus {
        case "PASSED": self = .passed
        case "IN_PROGRESS": self = .inProgress
        case "PENDING": self = .pending
        case "FAILED": self = .failed
        case "POSTPONED": self = .postponed
        default: self = .unknown
        }
    }
}

/// `ProgressSummary`: credit totals, recomputed by the server on every call.
struct ProgressSummary: Decodable, Equatable {
    let creditsPassed: Int
    let creditsInProgress: Int
    let creditsRemaining: Int
    let totalCredits: Int
    let percentComplete: Double
    let currentLevel: Int
}

/// `ElectiveOffering`: a course of one semester's elective bank.
struct ElectiveOffering: Decodable, Equatable, Identifiable {
    let sinuCode: String
    let name: String
    let credits: Int
    let weeklyHours: Double
    /// The slots it fills, by `pensumItemCode`. Empty means any elective slot.
    let slots: [String]

    var id: String { sinuCode }
}

/// `AcademicPlan`: the student's own arrangement of the pensum, the one thing they write. Only the
/// courses that moved are in `placements`; the rest sit where the pensum puts them.
struct AcademicPlan: Decodable, Equatable, Identifiable {
    let id: String
    let name: String
    let pensumCode: String
    let primary: Bool
    let placements: [Placement]
}

/// `Placement`: an item at another level, or an elective slot with a course chosen for it.
struct Placement: Decodable, Equatable {
    let pensumItemCode: String
    let plannedLevel: Int
    let electiveSinuCode: String?
    /// False: the chosen elective is not offered this semester, and the app says so.
    let electiveOffered: Bool?
}

/// `AcademicPlanRequest`.
struct AcademicPlanRequest: Encodable {
    let name: String
    let pensumCode: String
}

/// `PlacementRequest`. `electiveSinuCode` only for an elective slot; nil chooses none.
struct PlacementRequest: Encodable {
    let plannedLevel: Int
    let electiveSinuCode: String?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(plannedLevel, forKey: .plannedLevel)
        // Sent as an explicit null: "no course chosen" is a statement, not an omission.
        try container.encode(electiveSinuCode, forKey: .electiveSinuCode)
    }

    private enum CodingKeys: String, CodingKey { case plannedLevel, electiveSinuCode }
}
