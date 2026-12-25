import XCTest
@testable import KApp

/// The cases of the Kotlin client's `FlingTrackerTest`.
final class FlingTrackerTests: XCTestCase {
    private func one(_ x: Double, _ y: Double) -> [(x: Double, y: Double)] { [(x, y)] }
    private let two: [(x: Double, y: Double)] = [(300, 800), (700, 800)]

    func testAOneFingerDragLeavesWithItsSpeed() throws {
        var t = FlingTracker()
        for i in 0...10 { t.add(timeMs: i * 16, positions: one(100 + Double(i) * 20, 500)) } // 20 px per 16 ms
        let v = try XCTUnwrap(t.finish(timeMs: 168))
        XCTAssertEqual(v.x, 1250, accuracy: 60)
        XCTAssertEqual(v.y, 0, accuracy: 1)
    }

    func testAFlickOfAbout50MsThrows() throws {
        var t = FlingTracker()
        for (i, ms) in [0, 16, 32, 48].enumerated() { t.add(timeMs: ms, positions: one(100, 900 - Double(i) * 60)) }
        let v = try XCTUnwrap(t.finish(timeMs: 52))
        XCTAssertEqual(v.y, -3750, accuracy: 100)
    }

    func testDraggingStoppingAndLettingGoAfterAPauseDoesNotThrow() {
        var t = FlingTracker()
        for i in 0...10 { t.add(timeMs: i * 16, positions: one(100 + Double(i) * 20, 500)) }
        // The finger rests: no events, and the lift comes 200 ms after the last move.
        XCTAssertNil(t.finish(timeMs: 160 + 200))
    }

    func testAPinchThatLetsGoOfBothFingersDoesNotThrowTheCanvas() {
        var t = FlingTracker()
        for i in 0...8 { t.add(timeMs: i * 16, positions: two) }
        // One lifts: the centre would jump from 500 to 700 in one frame.
        t.add(timeMs: 144, positions: one(700, 800))
        t.add(timeMs: 160, positions: one(700, 800))
        XCTAssertNil(t.finish(timeMs: 170))
    }

    func testAPinchWhoseLastFingerThenDragsForAWhileDoesThrow() {
        var t = FlingTracker()
        for i in 0...8 { t.add(timeMs: i * 16, positions: two) }
        for i in 9...20 { t.add(timeMs: i * 16, positions: one(700 + Double(i - 9) * 20, 800)) }
        XCTAssertNotNil(t.finish(timeMs: 325))
    }

    func testLiftingOneFingerBeforeTheOtherIsNotReadAsAFastMove() throws {
        var t = FlingTracker()
        for i in 0...8 { t.add(timeMs: i * 16, positions: two) }
        // The finger left stays put, then lifts: the speed is zero, not the jump.
        for i in 9...20 { t.add(timeMs: i * 16, positions: one(700, 800)) }
        let v = try XCTUnwrap(t.finish(timeMs: 325))
        XCTAssertEqual(v.x, 0, accuracy: 0.01)
    }

    func testADragThatStartsWithOneFingerAndEndsWithTwoDoesNotThrow() {
        var t = FlingTracker()
        for i in 0...6 { t.add(timeMs: i * 16, positions: one(100 + Double(i) * 30, 500)) }
        t.add(timeMs: 112, positions: [(280, 500), (600, 500)])
        XCTAssertNil(t.finish(timeMs: 120))
    }

    func testATouchThatNeverMovedHasNoSpeedAndTheTrackerStartsCleanAgain() {
        var t = FlingTracker()
        t.add(timeMs: 0, positions: one(10, 10))
        XCTAssertNil(t.finish(timeMs: 10))
        for i in 0...10 { t.add(timeMs: 1000 + i * 16, positions: one(0, Double(i) * 10)) }
        XCTAssertNotNil(t.finish(timeMs: 1165))
    }
}
