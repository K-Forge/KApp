import SwiftUI
import XCTest
@testable import KApp

final class TodayStripTests: XCTestCase {
    func testADayThatFitsFillsTheWidthInProportion() {
        let layout = TodayStripLayout(spans: [(480, 600), (660, 720)], minute: 540, available: 480)
        XCTAssertEqual(layout.blocks.map(\.x), [0, 360])
        XCTAssertEqual(layout.blocks.map(\.width), [240, 120])
        XCTAssertEqual(layout.width, 480)
        XCTAssertEqual(layout.nowX, 120)
    }

    func testALongDayKeepsItsBlocksWideAndRunsPastTheScreen() {
        let layout = TodayStripLayout(spans: [(420, 480), (1200, 1260)], minute: 400, available: 335)
        XCTAssertEqual(layout.blocks[0].width, 60 * TodayStripLayout.minPointsPerMinute, accuracy: 0.001)
        XCTAssertGreaterThan(layout.width, 335)
        XCTAssertNil(layout.nowX, "no line before the first class")
    }

    func testADayWithNoClassesHasNothingToDraw() {
        XCTAssertTrue(TodayStripLayout(spans: [], minute: 600, available: 335).blocks.isEmpty)
    }

    func testTheInkIsDarkOnLimeAndWhiteOnPurple() {
        XCTAssertTrue(Color.inkIsDark(onApiHex: "#C9D329"), "never white on lime")
        XCTAssertFalse(Color.inkIsDark(onApiHex: "#522567"))
        XCTAssertFalse(Color.inkIsDark(onApiHex: nil))
    }
}
