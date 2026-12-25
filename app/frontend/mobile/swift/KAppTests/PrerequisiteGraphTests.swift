import XCTest
@testable import KApp

/// The cases of the Kotlin client's `SemaphoreChainsTest`.
final class PrerequisiteGraphTests: XCTestCase {
    private func graph(_ courses: PensumCourse...) -> PrerequisiteGraph { PrerequisiteGraph(courses: courses) }

    func testAChainOpensEverythingAfterItAndRequiresEverythingBefore() {
        let g = graph(fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a"]), fixtureCourse("c", 3, requires: ["b"]))
        XCTAssertEqual(g.opens("a"), 2)
        XCTAssertEqual(g.downstream("a"), ["b", "c"])
        XCTAssertEqual(g.upstream("c"), ["a", "b"])
        XCTAssertEqual(g.chain("b"), ["a", "b", "c"])
    }

    func testADiamondCountsTheCourseAtTheBottomOnce() {
        let g = graph(
            fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a"]), fixtureCourse("c", 2, requires: ["a"]),
            fixtureCourse("d", 3, requires: ["b", "c"])
        )
        XCTAssertEqual(g.opens("a"), 3)
        XCTAssertEqual(g.upstream("d"), ["a", "b", "c"])
    }

    func testACourseThatOpensNothingSaysZero() {
        let g = graph(fixtureCourse("a", 1), fixtureCourse("b", 2))
        XCTAssertEqual(g.opens("b"), 0)
        XCTAssertEqual(g.chain("b"), ["b"])
    }

    func testACycleInTheDataEndsAndNeverCountsTheCourseItself() {
        let g = graph(
            fixtureCourse("a", 1, requires: ["c"]), fixtureCourse("b", 2, requires: ["a"]),
            fixtureCourse("c", 3, requires: ["b"]), fixtureCourse("s", 1, requires: ["s"])
        )
        XCTAssertEqual(g.downstream("a"), ["b", "c"])
        XCTAssertEqual(g.opens("a"), 2)
        XCTAssertEqual(g.opens("s"), 0)
    }

    func testAPrerequisiteOutsideThePensumIsIgnored() {
        let g = graph(fixtureCourse("a", 2, requires: ["ghost"]))
        XCTAssertTrue(g.requires("a").isEmpty)
    }

    // Beyond Kotlin's cases: what 2.0.2 added, and the order the lanes depend on.

    func testAnElectiveSlotCanBeAPrerequisiteAndIsANormalNode() {
        let g = graph(
            fixtureCourse("e", 3, elective: true), fixtureCourse("p", 4, requires: ["e"]),
            fixtureCourse("q", 5, requires: ["p"])
        )
        XCTAssertEqual(g.requires("p"), ["e"])
        XCTAssertEqual(g.downstream("e"), ["p", "q"])
    }

    func testARepeatedPrerequisiteCountsOnce() {
        let g = graph(fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a", "a"]))
        XCTAssertEqual(g.requires("b"), ["a"])
    }

    func testWhatACourseOpensComesInThePensumsOrder() {
        let g = graph(
            fixtureCourse("a", 1), fixtureCourse("z", 2, requires: ["a"]), fixtureCourse("m", 2, requires: ["a"]),
            fixtureCourse("b", 2, requires: ["a"])
        )
        XCTAssertEqual(g.opensDirectly("a"), ["z", "m", "b"])
    }

    func testALongChainDoesNotOverflowTheStack() {
        let courses = (0..<5000).map { fixtureCourse("c\($0)", $0 + 1, requires: $0 == 0 ? [] : ["c\($0 - 1)"]) }
        XCTAssertEqual(PrerequisiteGraph(courses: courses).opens("c0"), 4999)
    }
}
