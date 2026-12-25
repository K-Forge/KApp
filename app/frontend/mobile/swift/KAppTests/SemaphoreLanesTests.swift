import XCTest
@testable import KApp

/// The cases of the Kotlin client's `SemaphoreLanesTest`.
final class SemaphoreLanesTests: XCTestCase {

    func testAChainSharesOneRowAndChainsThatOverlapInLevelsGetTheirOwn() {
        let p = fixturePensum(
            fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a"]), fixtureCourse("c", 3, requires: ["b"]),
            fixtureCourse("x", 2), fixtureCourse("y", 3, requires: ["x"])
        )
        let rows = layoutLanes(p).rows
        XCTAssertEqual(rows["a"], rows["b"])
        XCTAssertEqual(rows["b"], rows["c"])
        XCTAssertEqual(rows["x"], rows["y"])
        XCTAssertNotEqual(rows["a"], rows["x"])
    }

    func testChainsThatNeverShareALevelPackIntoTheSameRow() {
        let p = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a"]), fixtureCourse("c", 4))
        let rows = layoutLanes(p).rows
        XCTAssertEqual(rows["a"], rows["c"])
    }

    func testBandsGoMainElectivesThenTheLastAreaWithHalfARowBetween() {
        let p = fixturePensum(
            fixtureCourse("m", 1), fixtureCourse("e", 1, elective: true), fixtureCourse("f", 1, area: "Z")
        )
        let layout = layoutLanes(p)
        XCTAssertEqual(layout.rows["m"], 0)
        XCTAssertEqual(layout.rows["e"], 1.5)
        XCTAssertEqual(layout.rows["f"], 3)
        XCTAssertEqual(layout.height, 4.5)
    }

    func testTheSamePensumAlwaysGivesTheSameRows() {
        let p = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a"]), fixtureCourse("c", 1))
        XCTAssertEqual(layoutLanes(p), layoutLanes(p))
    }

    func testACycleStillLaysOutEveryCourse() {
        let p = fixturePensum(fixtureCourse("a", 1, requires: ["b"]), fixtureCourse("b", 2, requires: ["a"]))
        XCTAssertEqual(Set(layoutLanes(p).rows.keys), ["a", "b"])
    }

    func testOneLinkPerPrerequisiteInThePensum() {
        let p = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a", "ghost"]))
        XCTAssertEqual(canvasLinks(p), [CanvasLink(from: "a", to: "b")])
    }

    func testAnElbowLeavesTheRightEdgeTurnsInTheGapAndEntersTheLeftEdge() {
        let points = CanvasGeometry().elbow(fromLevel: 1, fromRow: 0, toLevel: 2, toRow: 2)
        XCTAssertEqual(points.first, CanvasPoint(x: 168, y: 49))
        XCTAssertEqual(points[1], CanvasPoint(x: 192, y: 49))
        XCTAssertEqual(points[2], CanvasPoint(x: 192, y: 209))
        XCTAssertEqual(points.last, CanvasPoint(x: 216, y: 209))
    }

    func testAnElectiveSlotThatIsAPrerequisiteDrawsALineFromItsCell() {
        let p = fixturePensum(fixtureCourse("e", 3, elective: true), fixtureCourse("p", 4, requires: ["e"]))
        XCTAssertEqual(canvasLinks(p), [CanvasLink(from: "e", to: "p")])
        XCTAssertNotNil(layoutLanes(p).rows["e"])
    }

    /// The pensum the Kotlin demo serves, read from the repository, so the two clients lay out the
    /// same file.
    func testTheReal1015PensumIsLaidOutWholeInAFewRowsWithChainsOnOneRow() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api/catalog/pensums/1015.json")
        let p = try JSONDecoder().decode(Pensum.self, from: Data(contentsOf: file))
        let layout = layoutLanes(p)
        XCTAssertEqual(layout.rows.count, p.courses.count)
        // Every course sits where no other course of its own row and level is.
        let cells = Dictionary(grouping: p.courses) { "\(layout.rows[$0.pensumItemCode] ?? -1)/\($0.level)" }
        XCTAssertTrue(cells.values.allSatisfy { $0.count == 1 })
        // A course that continues a chain shares its row with one of its prerequisites.
        XCTAssertTrue(p.courses.contains { course in
            course.prerequisites.contains { layout.rows[$0] != nil && layout.rows[$0] == layout.rows[course.pensumItemCode] }
        })
        XCTAssertLessThan(layout.height, 30)
    }
}
