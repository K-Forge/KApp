import XCTest
@testable import KApp

/// The same cases as Android's PlanPaintingTest.
final class PlanPaintingTests: XCTestCase {
    // The student is in progress at level 3 with "now", has passed "p".
    private let pensum = fixturePensum(
        fixtureCourse("p", 1), fixtureCourse("now", 3), fixtureCourse("a", 4),
        fixtureCourse("b", 5, requires: ["a"]), fixtureCourse("c", 6, requires: ["b"]),
        fixtureCourse("pa", 4, requires: ["p"]), fixtureCourse("n2", 4, requires: ["now"]),
        fixtureCourse("fail", 2)
    )
    private lazy var student = fixtureSemaphore(
        fixtureEntry("p", "PASSED", period: "20251"), fixtureEntry("now", "IN_PROGRESS", period: "20252"),
        fixtureEntry("fail", "FAILED", period: "20251")
    )

    private var links: [CanvasLink] { canvasLinks(pensum) }
    private var period: StudentPeriod { studentPeriod(pensum: pensum, semaphore: student) }

    private func items(_ moves: [(String, Int)]) -> [SemaphoreItem] {
        let plan = AcademicPlan(
            id: "1", name: "Plan", pensumCode: "T", primary: true,
            placements: moves.map { Placement(pensumItemCode: $0.0, plannedLevel: $0.1, electiveSinuCode: nil, electiveOffered: nil) }
        )
        return buildSemaphore(pensum: pensum, semaphore: student, eligible: [], plan: plan).flatMap(\.items)
    }

    func testThePensumAsPublishedWarnsOfNothing() {
        XCTAssertTrue(orderWarnings(items: items([]), links: links, period: period).isEmpty)
    }

    func testACoursePutBeforeItsPrerequisiteTurnsTheLineAndInTheSameSemesterToo() {
        XCTAssertEqual(orderWarnings(items: items([("b", 4)]), links: links, period: period), [CanvasLink(from: "a", to: "b")])
        XCTAssertEqual(orderWarnings(items: items([("b", 5), ("a", 5)]), links: links, period: period), [CanvasLink(from: "a", to: "b")])
    }

    func testMovingAPrerequisiteLaterThanWhatNeedsItWarnsOnThatLine() {
        XCTAssertEqual(orderWarnings(items: items([("a", 6)]), links: links, period: period), [CanvasLink(from: "a", to: "b")])
    }

    func testAPassedPrerequisiteNeverWarnsAndOneInProgressIsAtTheCurrentLevel() {
        XCTAssertTrue(orderWarnings(items: items([("pa", 4)]), links: links, period: period).isEmpty)
        XCTAssertEqual(orderWarnings(items: items([("n2", 3)]), links: links, period: period), [CanvasLink(from: "now", to: "n2")])
        XCTAssertTrue(orderWarnings(items: items([("n2", 4)]), links: links, period: period).isEmpty)
    }

    func testTheNoticeNamesTheCourseThatGoesFirstOrTheOneNowTooEarly() {
        let moved = items([("b", 4)])
        let w = orderWarnings(items: moved, links: links, period: period)
        guard case .goesFirst(let first) = orderNotice(code: "b", items: moved, warnings: w) else { return XCTFail() }
        XCTAssertEqual(first.course.pensumItemCode, "a")
        let later = items([("a", 6)])
        let w2 = orderWarnings(items: later, links: links, period: period)
        guard case .tooEarly(let dependent) = orderNotice(code: "a", items: later, warnings: w2) else { return XCTFail() }
        XCTAssertEqual(dependent.course.pensumItemCode, "b")
        XCTAssertNil(orderNotice(code: "c", items: moved, warnings: w))
    }

    func testOnlyWhatIsStillAheadCanBePaintedAndTheSameSemesterWritesNothing() {
        var all: [String: SemaphoreItem] = [:]
        for item in items([]) { all[item.course.pensumItemCode] = item }
        XCTAssertEqual(paintOutcome(item: all["a"]!, level: 6), .place(6))
        XCTAssertEqual(paintOutcome(item: all["a"]!, level: 4), .same)
        XCTAssertEqual(paintOutcome(item: all["p"]!, level: 5), .refused(.passed))
        XCTAssertEqual(paintOutcome(item: all["now"]!, level: 5), .refused(.inProgress))
        XCTAssertEqual(paintOutcome(item: all["fail"]!, level: 5), .refused(.failed))
    }

    func testTheSemesterOfALevelCountsFromTheCurrentOne() {
        let all = items([])
        XCTAssertEqual(semesterOfLevel(items: all, period: period, level: 3), 2)
        XCTAssertEqual(semesterOfLevel(items: all, period: period, level: 5), 4)
        XCTAssertNil(semesterOfLevel(items: all, period: period, level: 2))
    }

    func testAPlanStretchesOneSemesterPastTheFurthestAndNeverPastTwelveAndNothingIsOfferedBehind() {
        XCTAssertEqual(plannableLevels(pensumLevels: 10, plan: nil), 1...11)
        let far = AcademicPlan(id: "1", name: "x", pensumCode: "T", primary: true, placements: [
            Placement(pensumItemCode: "a", plannedLevel: 12, electiveSinuCode: nil, electiveOffered: nil)
        ])
        XCTAssertEqual(plannableLevels(pensumLevels: 10, plan: far), 1...12)
        XCTAssertEqual(allowedLevels(status: .eligible, currentLevel: 10, pensumLevels: 10, plan: nil), [10, 11])
        XCTAssertEqual(allowedLevels(status: .passed, currentLevel: 1, pensumLevels: 10, plan: nil), [])
        XCTAssertEqual(allowedLevels(status: .failed, currentLevel: 1, pensumLevels: 10, plan: nil), [])
    }
}
