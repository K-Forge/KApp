import XCTest
@testable import KApp

/// Horario's time axis: where a class goes, how tall, and who shares a row.
final class TimeAxisTests: XCTestCase {

    private func lesson(_ name: String, _ start: String, _ end: String) -> ClassOccurrence {
        ClassOccurrence(
            sectionCode: name, sinuCode: "1", pensumItemCode: nil, courseName: name, group: "1", professor: "",
            startTime: start, endTime: end, blocks: 1, sede: "", buildingCode: nil, room: nil, color: "#539392"
        )
    }

    func testTheAxisRunsFromTheFirstClassToTheLastRoundedToWholeHours() {
        let axis = TimeAxis(classes: [lesson("A", "14:20", "16:00"), lesson("B", "18:15", "20:30")])!
        XCTAssertEqual(axis.startMinute, 14 * 60)
        XCTAssertEqual(axis.endMinute, 21 * 60)
        XCTAssertEqual(axis.hours, [14, 15, 16, 17, 18, 19, 20, 21])
    }

    func testAClassThatEndsOnTheHourDoesNotAddAnEmptyHour() {
        let axis = TimeAxis(classes: [lesson("A", "08:00", "10:00")])!
        XCTAssertEqual(axis.endMinute, 10 * 60)
    }

    func testAWeekWithNoClassesHasNoAxis() {
        XCTAssertNil(TimeAxis(classes: []))
    }

    func testAClassIsAsTallAsItIsLongAndStartsWhereItStarts() {
        let short = lesson("Short", "14:00", "15:00")
        let long = lesson("Long", "16:15", "19:15")
        let axis = TimeAxis(classes: [short, long])!
        let placed = axis.placements(of: [long, short])
        XCTAssertEqual(placed.map(\.occurrence.courseName), ["Short", "Long"])
        XCTAssertEqual(placed[0].top, 0)
        XCTAssertEqual(placed[0].height, 60)
        XCTAssertEqual(placed[1].top, 135)
        XCTAssertEqual(placed[1].height, 180)
        XCTAssertEqual(placed[1].height, 3 * placed[0].height, "three hours look three times one")
    }

    func testClassesThatDoNotOverlapEachTakeTheWholeWidth() {
        let a = lesson("A", "08:00", "10:00"), b = lesson("B", "10:00", "12:00")
        let placed = TimeAxis(classes: [a, b])!.placements(of: [a, b])
        XCTAssertEqual(placed.map(\.columns), [1, 1])
        XCTAssertEqual(placed.map(\.column), [0, 0])
    }

    func testOverlappingClassesGoSideBySideEachWithItsOwnTime() {
        let a = lesson("A", "08:00", "10:00"), b = lesson("B", "09:00", "11:00")
        let placed = TimeAxis(classes: [a, b])!.placements(of: [b, a])
        XCTAssertEqual(placed.map(\.column), [0, 1])
        XCTAssertEqual(placed.map(\.columns), [2, 2])
        XCTAssertEqual(placed.map(\.top), [0, 60])
    }

    func testAColumnIsReusedOnceItsClassIsOver() {
        // A is long; B and C overlap A but not each other, so they share the second column.
        let a = lesson("A", "08:00", "12:00"), b = lesson("B", "08:30", "09:30"), c = lesson("C", "10:00", "11:00")
        let placed = TimeAxis(classes: [a, b, c])!.placements(of: [a, b, c])
        XCTAssertEqual(placed.map(\.column), [0, 1, 1])
        XCTAssertEqual(placed.map(\.columns), [2, 2, 2])
    }

    func testTwoSeparateClustersDoNotShareAWidth() {
        let a = lesson("A", "08:00", "09:00"), b = lesson("B", "08:30", "09:30"), c = lesson("C", "14:00", "15:00")
        let placed = TimeAxis(classes: [a, b, c])!.placements(of: [a, b, c])
        XCTAssertEqual(placed.map(\.columns), [2, 2, 1])
    }

    func testAClassThatCannotBeReadIsLeftOutNotDrawnWrong() {
        let broken = lesson("Broken", "25:00", "26:00")
        let ok = lesson("Ok", "08:00", "09:00")
        XCTAssertEqual(TimeAxis(classes: [broken, ok])!.placements(of: [broken, ok]).map(\.occurrence.courseName), ["Ok"])
    }

    func testNowIsOnTheAxisOnlyInsideIt() {
        let axis = TimeAxis(classes: [lesson("A", "14:00", "16:00")])!
        XCTAssertEqual(axis.offset(ofMinute: 14 * 60 + 35), 35)
        XCTAssertNil(axis.offset(ofMinute: 13 * 60))
        XCTAssertNil(axis.offset(ofMinute: 17 * 60))
    }

    // MARK: Where a day opens

    func testAnEmptyTodayOpensAtTheTopNotAtNow() {
        let a = lesson("A", "08:00", "10:00")
        let axis = TimeAxis(classes: [a, lesson("B", "14:00", "16:00")])!
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[]], nowMinute: 16 * 60), 0)
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[], []], nowMinute: 9 * 60), 0)
    }

    func testTodayWithClassesOpensAtNow() {
        let a = lesson("A", "08:00", "10:00"), b = lesson("B", "14:00", "16:00")
        let axis = TimeAxis(classes: [a, b])!
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[a, b]], nowMinute: 11 * 60), 180)
    }

    func testDuringAClassTodayOpensAtItsStart() {
        let a = lesson("A", "08:00", "10:00"), b = lesson("B", "14:00", "16:00")
        let axis = TimeAxis(classes: [a, b])!
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[a, b]], nowMinute: 15 * 60), 360)
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[a, b]], nowMinute: 9 * 60 + 30), 0)
    }

    func testTodayWithNowOutsideTheAxisOpensAtItsFirstClass() {
        let a = lesson("A", "08:00", "10:00"), b = lesson("B", "14:00", "16:00")
        let axis = TimeAxis(classes: [a, b])!
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[b]], nowMinute: 20 * 60), 360)
    }

    func testAnotherDayOpensAtItsFirstClass() {
        let a = lesson("A", "08:00", "10:00"), b = lesson("B", "14:00", "16:00")
        let axis = TimeAxis(classes: [a, b])!
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[b]], nowMinute: nil), 360)
        // 2 días: the earlier of the two days' first classes.
        XCTAssertEqual(axis.openingOffset(classesPerDay: [[b], [a]], nowMinute: nil), 0)
    }
}
