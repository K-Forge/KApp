import XCTest
@testable import KApp

@MainActor
final class TodayScrubTests: XCTestCase {
    // 07:00 to 09:00 and 11:00 to 13:00, on a strip as wide as the day is long: a point a minute would squeeze, so 1.2.
    private var layout: TodayStripLayout { TodayStripLayout(spans: [(420, 540), (660, 780)], minute: 480, available: 360) }

    func testTheStartOfTheStripIsTheStartOfTheDay() {
        XCTAssertEqual(layout.minute(atX: 0), 420)
    }

    func testAPointOfTheStripIsItsTimeInStepsOfFiveMinutes() {
        XCTAssertEqual(layout.minute(atX: 72), 480)
        XCTAssertEqual(layout.minute(atX: 76), 485)
    }

    func testItNeverLeavesTheDay() {
        XCTAssertEqual(layout.minute(atX: -50), 420)
        XCTAssertEqual(layout.minute(atX: 5000), 780)
    }

    func testADayWithoutClassesHasNoTimes() {
        XCTAssertNil(TodayStripLayout(spans: [], minute: 480, available: 360).minute(atX: 10))
    }

    func testTheTimeIsSaidIn24Hours() {
        XCTAssertEqual(DayView.time(485), "08:05")
        XCTAssertEqual(DayView.time(1_020), "17:00")
    }
}
