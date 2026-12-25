import XCTest
@testable import KApp

/// The cases of the Kotlin client's `SemesterTakenTest`, and of the join it reads from.
final class SemesterTakenTests: XCTestCase {
    private let pensum = fixturePensum(
        fixtureCourse("p1", 1), fixtureCourse("p2", 2), fixtureCourse("p3", 3), fixtureCourse("p4", 4),
        fixtureCourse("back", 1), fixtureCourse("fut", 6), fixtureCourse("fail", 2),
        fixtureCourse("noper", 1)
    )

    private func taken(_ s: StudentSemaphore, plan: AcademicPlan? = nil) -> [String: Int] {
        let items = buildSemaphore(pensum: pensum, semaphore: s, eligible: [], plan: plan).flatMap(\.items)
        return semesterTaken(items: items, period: studentPeriod(pensum: pensum, semaphore: s))
    }

    // A student who skipped a period: 20241, 20251 (nothing in 20242), 20252 is now.
    private var student: StudentSemaphore {
        fixtureSemaphore(
            fixtureEntry("p1", "PASSED", period: "20241"), fixtureEntry("p2", "PASSED", period: "20251"),
            fixtureEntry("p3", "PASSED", period: "20251"), fixtureEntry("fail", "FAILED", period: "20251"),
            fixtureEntry("p4", "IN_PROGRESS", period: "20252"), fixtureEntry("noper", "PASSED")
        )
    }

    private func plan(_ placements: Placement...) -> AcademicPlan {
        AcademicPlan(id: "1", name: "Plan", pensumCode: "T", primary: true, placements: placements)
    }

    private func placement(_ code: String, _ level: Int) -> Placement {
        Placement(pensumItemCode: code, plannedLevel: level, electiveSinuCode: nil, electiveOffered: nil)
    }

    func testPastAndCurrentCoursesCountThePeriodsTheStudentActuallyStudied() {
        let t = taken(student)
        XCTAssertEqual(t["p1"], 1)
        XCTAssertEqual(t["p2"], 2)
        XCTAssertEqual(t["p3"], 2)
        XCTAssertEqual(t["p4"], 3)
    }

    func testAPassedCourseWithNoPeriodHasNoNumber() {
        XCTAssertNil(taken(student)["noper"])
    }

    func testACourseAheadIsTheCurrentPositionPlusTheDistanceInLevels() {
        // Level 6 against current level 4: two semesters after the current, which is the third.
        XCTAssertEqual(taken(student)["fut"], 5)
    }

    func testAPlanMovesTheNumberOfACourseAhead() {
        XCTAssertEqual(taken(student, plan: plan(placement("fut", 8)))["fut"], 7)
    }

    func testAFailedCourseGetsTheSemesterInWhichItIsRepeated() {
        XCTAssertEqual(taken(student)["fail"], 4)
    }

    func testACourseLeftBehindAndNotPlannedHasNoNumberAndAPlanToTheFutureGivesOne() {
        XCTAssertNil(taken(student)["back"])
        XCTAssertEqual(taken(student, plan: plan(placement("back", 5)))["back"], 4)
    }

    func testWithNothingInProgressTheNextSemesterIsTheOneAfterTheLastStudied() {
        let s = fixtureSemaphore(
            fixtureEntry("p1", "PASSED", period: "20241"), fixtureEntry("p2", "PASSED", period: "20251"),
            fixtureEntry("p3", "PASSED", period: "20252"), fixtureEntry("p4", "PASSED", period: "20261")
        )
        // Highest passed level 4, so the current level is 5, the fifth semester studied; level 6
        // is the one after it.
        XCTAssertEqual(taken(s)["fut"], 6)
    }

    func testANewStudentWithNoPeriodsStartsAtOne() {
        XCTAssertEqual(taken(fixtureSemaphore())["fut"], 6)
    }

    func testACurrentCourseWithNoPeriodLeavesTheFutureWithoutNumbersInsteadOfGuessing() {
        let s = fixtureSemaphore(fixtureEntry("p1", "PASSED", period: "20241"), fixtureEntry("p4", "IN_PROGRESS"))
        XCTAssertNil(taken(s)["fut"])
    }

    // The join itself: the part of `buildSemaphore` the numbers depend on.

    func testAPlanMovesOnlyWhatIsStillAheadAndAFailedCourseGoesToTheNextPeriod() {
        let levels = buildSemaphore(
            pensum: pensum, semaphore: student, eligible: ["fut"],
            plan: plan(placement("fut", 8), placement("p1", 7), placement("fail", 9))
        )
        func level(of code: String) -> SemaphoreItem? { levels.flatMap(\.items).first { $0.course.pensumItemCode == code } }
        XCTAssertEqual(level(of: "fut")?.level, 8)
        XCTAssertEqual(level(of: "fut")?.movedFrom, 6)
        XCTAssertEqual(level(of: "fut")?.status, .eligible)
        XCTAssertEqual(level(of: "p1")?.level, 1, "a passed course stays where it is")
        XCTAssertEqual(level(of: "fail")?.level, 5, "a failed course is repeated in the next period")
        XCTAssertEqual(levels.count, 8, "the levels run to the furthest one a plan uses")
    }

    func testAnItemSinuHasNoRecordOfIsPendingAndBlockedUnlessEligible() {
        XCTAssertEqual(DrawnStatus(entry: nil, eligible: false), .blocked)
        XCTAssertEqual(DrawnStatus(entry: nil, eligible: true), .eligible)
        XCTAssertEqual(DrawnStatus(entry: fixtureEntry("a", "CONVALIDADA"), eligible: true), .unknown)
    }
}
