import XCTest
@testable import KApp

@MainActor
final class ScheduleNoWeekTests: XCTestCase {

    func testAWeekWithoutTimetableIsNotSaidAsHavingNone() {
        XCTAssertEqual(ScheduleText.noWeek(hasTimetable: true).title, "Sin horario para esta semana")
        XCTAssertEqual(ScheduleText.noWeek(hasTimetable: false).title, "Todavía no tienes horario")
    }
}
