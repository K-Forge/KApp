import XCTest
@testable import KApp

/// The calendar arithmetic of Horario: Monday-first weeks, the month grid and the month's marks.
final class ScheduleCalendarTests: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func day(_ text: String) -> Date { calendar.date(text)! }

    func testDatesRoundTripAsTheContractWritesThem() {
        XCTAssertEqual(calendar.text(day("2026-09-21")), "2026-09-21")
        XCTAssertNil(calendar.date("21/09/2026"))
        XCTAssertNil(calendar.date("2026-9-2"))
    }

    func testWeeksRunMondayToSunday() {
        XCTAssertEqual(calendar.weekdayIndex(day("2026-09-21")), 0)
        XCTAssertEqual(calendar.weekdayIndex(day("2026-09-27")), 6)
        XCTAssertEqual(calendar.text(calendar.startOfWeek(day("2026-09-27"))), "2026-09-21")
        XCTAssertEqual(calendar.text(calendar.startOfWeek(day("2026-09-21"))), "2026-09-21")
    }

    func testAWeekCrossesTheMonthAndTheYear() {
        XCTAssertEqual(calendar.text(calendar.startOfWeek(day("2027-01-02"))), "2026-12-28")
    }

    func testAMonthStartingOnASundayHasSixEmptyCellsFirst() {
        // 1 Feb 2026 is a Sunday: six empty cells, 28 days, and one more to close the row.
        let grid = calendar.monthGrid(day("2026-02-10"))
        XCTAssertEqual(grid.first?.prefix(6).compactMap { $0 }.count, 0)
        XCTAssertEqual(grid.first?[6], day("2026-02-01"))
        XCTAssertTrue(grid.allSatisfy { $0.count == 7 })
        XCTAssertEqual(grid.joined().compactMap { $0 }.count, 28)
        XCTAssertEqual(grid.count, 5)
    }

    func testAMonthCanNeedSixRows() {
        // 1 Mar 2026 is a Sunday and March has 31 days: 6 + 31 = 37 cells.
        XCTAssertEqual(calendar.monthGrid(day("2026-03-01")).count, 6)
    }

    func testTheMonthCountsAClassOnlyInsideItsPeriodsBothEndsIncluded() {
        // Mondays: periods 7-14 Sep and 28 Sep-5 Oct. The 21st falls in the gap.
        let marks = calendar.classesPerDay(ScheduleFixtures.schedule(), in: day("2026-09-01"))
        XCTAssertEqual(marks[day("2026-09-07")], 1)
        XCTAssertEqual(marks[day("2026-09-14")], 1)
        XCTAssertNil(marks[day("2026-09-21")])
        XCTAssertEqual(marks[day("2026-09-28")], 1)
        XCTAssertEqual(marks.count, 3)
    }

    func testTheMonthSkipsAMeetingOnAnotherWeekdayAndAnUnknownOne() {
        var schedule = ScheduleFixtures.schedule()
        let odd = Meeting(dayOfWeek: "FUNDAY", startTime: "08:00", endTime: "09:00", blocks: 1,
                          periods: [MeetingPeriod(from: "2026-09-01", to: "2026-09-30", room: nil)])
        schedule = Schedule(
            period: schedule.period, programCode: nil, pensumCode: nil, level: nil, active: true,
            source: "SINU", readAt: schedule.readAt,
            sections: [Section(
                sectionCode: "1", sinuCode: "1", pensumItemCode: nil, courseName: "X", group: "1",
                sede: "S", buildingCode: nil, color: "#000000", meetings: [odd]
            )]
        )
        XCTAssertTrue(calendar.classesPerDay(schedule, in: day("2026-09-01")).isEmpty)
    }
}
