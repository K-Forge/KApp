import XCTest
@testable import KApp

/// Inicio's reading of the week, and which day is "Mañana".
@MainActor
final class HomeModelTests: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func at(_ text: String) -> Date { calendar.date(text)! }

    func testTomorrowIsTheNextDayWithClasses() async {
        let service = StubSchedule()
        // 2026-09-21 is a Monday: classes on Monday only, so from Tuesday the next one is next Monday.
        // The stub answers by the exact date asked; the real server snaps it to the week.
        service.weeks["2026-09-22"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [ScheduleFixtures.occurrence()]))
        service.weeks["2026-09-28"] = .success(ScheduleFixtures.week(start: "2026-09-28", end: "2026-10-04", monday: [ScheduleFixtures.occurrence(), ScheduleFixtures.occurrence(start: "08:00", end: "10:00")]))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-22"))
        guard case .loaded(let weeks) = model.weeks else { return XCTFail("\(model.weeks)") }
        XCTAssertEqual(service.weekCalls, ["2026-09-22", "2026-09-28"])
        let next = weeks.upcoming(after: at("2026-09-22"), calendar: calendar)
        XCTAssertEqual(next?.date, at("2026-09-28"))
        XCTAssertEqual(next?.classes.count, 2)
    }

    func testTheNextWeekIsNotReadWhenThisOneStillHasADayLeft() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [ScheduleFixtures.occurrence()]))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21").addingTimeInterval(3600))
        // Monday's class is today, nothing after it this week: the next week is read.
        XCTAssertEqual(service.weekCalls.count, 2)
    }

    func testNoTimetableIsAStateNotAnError() async {
        let model = HomeModel(service: StubSchedule(), calendar: calendar)
        await model.load(now: at("2026-09-21"))
        XCTAssertEqual(model.weeks, .none)
    }

    func testAFailedRefreshKeepsWhatWasReadAndSaysItIsOld() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [ScheduleFixtures.occurrence()]))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        service.weeks["2026-09-21"] = .failure(.offline)
        await model.load(now: at("2026-09-21"))
        XCTAssertTrue(model.isStale)
        guard case .loaded = model.weeks else { return XCTFail("the old reading must stay") }
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27"))
        await model.load(now: at("2026-09-21"))
        XCTAssertFalse(model.isStale)
    }

    func testAFirstReadThatFailsIsAnError() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .failure(.offline)
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        XCTAssertEqual(model.weeks, .failed(.offline))
    }
}
