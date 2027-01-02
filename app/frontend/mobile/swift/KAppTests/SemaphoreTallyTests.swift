import XCTest
@testable import KApp

/// The credits the header of Semáforo says.
final class SemaphoreTallyTests: XCTestCase {

    private func items(_ entries: StudentProgressCourse...) -> [SemaphoreItem] {
        let pensum = fixturePensum(
            fixtureCourse("1", 1), fixtureCourse("2", 1), fixtureCourse("3", 2), fixtureCourse("4", 2)
        )
        let semaphore = StudentSemaphore(
            programCode: "P", pensumCode: "T", currentLevel: 2, source: "TEST", readAt: "x", courses: entries
        )
        return buildSemaphore(pensum: pensum, semaphore: semaphore, eligible: [], plan: nil).flatMap(\.items)
    }

    func testCountsPassedAndInProgressOutOfThePlansTotal() {
        let tally = SemaphoreTally(
            items: items(fixtureEntry("1", "PASSED"), fixtureEntry("2", "PASSED"), fixtureEntry("3", "IN_PROGRESS")),
            planCredits: 12
        )
        XCTAssertEqual(tally.credits(.passed), 6)
        XCTAssertEqual(tally.credits(.inProgress), 3)
        XCTAssertEqual(tally.credits(.pending), 3)
        XCTAssertEqual(tally.percent, 50)
    }

    func testAPlanWithoutATotalIsCountedByItsCourses() {
        let tally = SemaphoreTally(items: items(fixtureEntry("1", "PASSED")), planCredits: 0)
        XCTAssertEqual(tally.total, 12)
        XCTAssertEqual(tally.percent, 25)
    }

    func testAFailedCourseIsStillPending() {
        XCTAssertEqual(SemaphoreLight(.failed), .pending)
        XCTAssertEqual(SemaphoreLight(.blocked), .pending)
    }
}
