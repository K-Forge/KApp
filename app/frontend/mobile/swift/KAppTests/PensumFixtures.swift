import Foundation
@testable import KApp

/// Pensum builders for the pure semáforo tests: the same fixtures as the Kotlin client's
/// `Fixtures.kt`, so both clients are tested on the same cases.
func fixtureCourse(
    _ code: String, _ level: Int, requires: [String] = [], area: String = "A", elective: Bool = false
) -> PensumCourse {
    PensumCourse(
        pensumItemCode: code, sinuCode: code, name: "Course \(code)", level: level, credits: 3,
        weeklyHours: 4, totalHours: 64, area: area, isElectiveSlot: elective, prerequisites: requires
    )
}

func fixturePensum(_ courses: PensumCourse..., levels: Int = 6) -> Pensum {
    Pensum(
        pensumCode: "T", programCode: "P", programName: "Test", totalCredits: 99, levels: levels,
        areas: [
            PensumArea(code: "A", name: "Main", color: "#000000", credits: 0),
            PensumArea(code: "Z", name: "Formation", color: "#000000", credits: 0),
        ],
        courses: courses
    )
}

func fixtureEntry(_ code: String, _ status: String, period: String? = nil) -> StudentProgressCourse {
    StudentProgressCourse(
        pensumItemCode: code, status: status, sinuStatus: nil, period: period, grade: nil,
        resolvedSinuCode: nil, resolvedName: nil
    )
}

func fixtureSemaphore(_ entries: StudentProgressCourse...) -> StudentSemaphore {
    StudentSemaphore(
        programCode: "P", pensumCode: "T", currentLevel: 4, source: "TEST", readAt: "x", courses: entries
    )
}
