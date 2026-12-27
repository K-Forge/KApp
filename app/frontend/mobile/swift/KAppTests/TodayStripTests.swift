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

    func testAClassWithNoReadableHourStaysOutOfTheStripAndOutOfTheDaysArithmetic() {
        let morning = ScheduleFixtures.occurrence(start: "08:00", end: "10:00", course: "A")
        let blank = ScheduleFixtures.occurrence(start: "", end: "12:00", course: "B")
        let backwards = ScheduleFixtures.occurrence(start: "16:00", end: "14:00", course: "C")
        let plan = DayPlan(classes: [blank, morning, backwards], minute: 540)
        XCTAssertEqual(plan.items, [.lesson(morning, .current)], "no midnight class, no gap back to it")
        XCTAssertEqual(plan.untimed, [blank, backwards])
    }

    /// WCAG's 4.5:1 between the text ink and a finished block, in both schemes, for the colours SINU's courses come in.
    @MainActor
    func testAFinishedClassCanStillBeRead() {
        let hexes: [UInt32] = [0x522567, 0x539392, 0xC9D329, 0xE8A5D4, 0xD51A65, 0x000000, 0xFFFFFF]
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let ink = channels(UIColor(KColor.text).resolvedColor(with: traits))
            let page = channels(UIColor(KColor.background).resolvedColor(with: traits))
            for hex in hexes {
                let fill = channels(UIColor(Color(apiHex: String(format: "#%06X", hex))))
                let block = zip(fill, page).map { $0 * FinishedBlock.fill + $1 * (1 - FinishedBlock.fill) }
                let light = max(luminance(ink), luminance(block)), dark = min(luminance(ink), luminance(block))
                XCTAssertGreaterThanOrEqual((light + 0.05) / (dark + 0.05), 4.5, "\(String(hex, radix: 16)) in style \(style.rawValue)")
            }
        }
    }

    private func channels(_ color: UIColor) -> [Double] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [Double(r), Double(g), Double(b)]
    }

    private func luminance(_ rgb: [Double]) -> Double {
        let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    func testTheInkIsDarkOnLimeAndWhiteOnPurple() {
        XCTAssertTrue(Color.inkIsDark(onApiHex: "#C9D329"), "never white on lime")
        XCTAssertFalse(Color.inkIsDark(onApiHex: "#522567"))
        XCTAssertFalse(Color.inkIsDark(onApiHex: nil))
    }
}
