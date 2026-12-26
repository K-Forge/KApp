import XCTest
@testable import KApp

/// How many lines of its name a class card on the axis holds: an hour is 64 pt, a card is 2 pt shorter
/// and never under 44.
final class LessonLinesTests: XCTestCase {
    private func lines(minutes: Double, scale: Double, narrow: Bool = false) -> Int {
        let height = max(CGFloat(minutes) * 64 / 60 - 2, 44)
        return LessonLines.nameLines(
            cardHeight: height,
            nameLine: CGFloat((narrow ? 16 : 20) * scale),
            roomLine: CGFloat(16 * scale)
        )
    }

    func testAtNormalSize() {
        XCTAssertEqual(lines(minutes: 45, scale: 1), 1)
        XCTAssertEqual(lines(minutes: 60, scale: 1), 1)
        XCTAssertEqual(lines(minutes: 90, scale: 1), 3)
        XCTAssertEqual(lines(minutes: 120, scale: 1), 4)
    }

    func testAtXXLarge() {
        XCTAssertEqual(lines(minutes: 45, scale: 1.23), 1)
        XCTAssertEqual(lines(minutes: 60, scale: 1.23), 1)
        XCTAssertEqual(lines(minutes: 90, scale: 1.23), 2)
        XCTAssertEqual(lines(minutes: 120, scale: 1.23), 3)
    }

    func testNarrowColumnsHoldOneMoreLineOfTheirSmallerFont() {
        XCTAssertEqual(lines(minutes: 90, scale: 1, narrow: true), 4)
        XCTAssertEqual(lines(minutes: 60, scale: 1, narrow: true), 2)
    }

    func testTheNameKeepsOneLineAndNeverMoreThanTheCap() {
        XCTAssertEqual(LessonLines.nameLines(cardHeight: 10, nameLine: 30, roomLine: 30), 1)
        XCTAssertEqual(LessonLines.nameLines(cardHeight: 1000, nameLine: 20, roomLine: 16), LessonLines.mostLines)
        XCTAssertEqual(LessonLines.nameLines(cardHeight: 100, nameLine: 0, roomLine: 16), 1)
    }
}
