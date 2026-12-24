import XCTest
@testable import KApp

/// Horario's state: the week, the arrows, the month, and the room of a class from the map.
@MainActor
final class ScheduleModelTests: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func model(_ schedule: StubSchedule, _ map: StubMap? = nil, today: String = "2026-09-23") -> ScheduleModel {
        ScheduleModel(service: schedule, map: map ?? StubMap(), today: calendar.date(today)!, calendar: calendar)
    }

    private func servedWeeks() -> StubSchedule {
        let service = StubSchedule()
        service.whole = .success(ScheduleFixtures.schedule())
        service.weeks["2026-09-21"] = .success(
            ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [ScheduleFixtures.occurrence()])
        )
        service.weeks["2026-09-28"] = .success(ScheduleFixtures.week(start: "2026-09-28", end: "2026-10-04"))
        return service
    }

    func testItOpensOnTodaysWeekAndWeekday() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
        XCTAssertEqual(schedule.selectedDay, 2)
        XCTAssertEqual(schedule.view, .day)
        XCTAssertEqual(schedule.classes(onWeekday: 0).count, 1)
    }

    func testAWeekAlreadyReadIsNotReadAgainWhenPagingBack() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.next()
        await schedule.previous()
        XCTAssertEqual(service.weekCalls, ["2026-09-21", "2026-09-28"])
        XCTAssertEqual(schedule.classes(onWeekday: 0).count, 1)
    }

    func testPullToRefreshReadsTheWeekAgain() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.reload()
        XCTAssertEqual(service.weekCalls, ["2026-09-21", "2026-09-21"])
    }

    func testPullToRefreshReadsTheWholeTimetableAgain() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.reload()
        XCTAssertEqual(service.wholeCalls, 2)
    }

    func testARefreshThatFailsKeepsTheMarksAlreadyDrawn() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        let marks = schedule.monthMarks
        XCTAssertFalse(marks.isEmpty)
        service.whole = .failure(.offline)
        await schedule.reload()
        XCTAssertEqual(schedule.monthMarks, marks)
        XCTAssertEqual(service.wholeCalls, 2)
    }

    func testTodayMovesWithTheCalendarWhenThePersonWasFollowingIt() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.refreshToday(calendar.date("2026-09-28")!)
        XCTAssertEqual(calendar.text(schedule.today), "2026-09-28")
        XCTAssertEqual(calendar.text(schedule.weekStart), "2026-09-28")
        XCTAssertEqual(schedule.selectedDay, 0)
        XCTAssertEqual(service.weekCalls, ["2026-09-21", "2026-09-28"])
    }

    func testTodayMovesWithinTheSameWeekWithoutReadingAgain() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.refreshToday(calendar.date("2026-09-24")!)
        XCTAssertEqual(schedule.selectedDay, 3)
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
    }

    func testAWeekThePersonChoseIsNotLeftWhenTheDayChanges() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.next()
        await schedule.refreshToday(calendar.date("2026-09-24")!)
        XCTAssertEqual(calendar.text(schedule.today), "2026-09-24")
        XCTAssertEqual(calendar.text(schedule.weekStart), "2026-09-28")
        XCTAssertEqual(service.weekCalls, ["2026-09-21", "2026-09-28"])
    }

    func testADayThePersonPickedInTodaysWeekIsKept() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        schedule.select(day: 4)
        await schedule.refreshToday(calendar.date("2026-09-24")!)
        XCTAssertEqual(schedule.selectedDay, 4)
        XCTAssertEqual(calendar.text(schedule.today), "2026-09-24")
    }

    func testTheSameDayChangesNothing() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.refreshToday(calendar.date("2026-09-23")!.addingTimeInterval(3600))
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
        XCTAssertEqual(schedule.selectedDay, 2)
    }

    func testNoTimetableIsAStateNotAnError() async {
        let schedule = model(StubSchedule())
        await schedule.load()
        XCTAssertEqual(schedule.week, .none)
        XCTAssertEqual(schedule.schedule, .none)
    }

    func testAFailureKeepsItsErrorForTheRetryCard() async {
        let service = servedWeeks()
        service.weeks["2026-09-21"] = .failure(.offline)
        let schedule = model(service)
        await schedule.load()
        XCTAssertEqual(schedule.week, .failed(.offline))
    }

    func testTheArrowsMoveAMonthInTheMonthViewAndAWeekElsewhere() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        schedule.show(.month)
        await schedule.next()
        XCTAssertEqual(calendar.text(schedule.month), "2026-10-01")
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
        schedule.show(.week)
        await schedule.next()
        XCTAssertEqual(calendar.text(schedule.weekStart), "2026-09-28")
    }

    func testATappedDayOpensInDiaOnItsWeek() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        schedule.show(.month)
        await schedule.openDay(calendar.date("2026-09-29")!)
        XCTAssertEqual(schedule.view, .day)
        XCTAssertEqual(schedule.selectedDay, 1)
        XCTAssertEqual(calendar.text(schedule.weekStart), "2026-09-28")
        XCTAssertEqual(service.weekCalls.last, "2026-09-28")
    }

    func testTheMonthIsMarkedFromTheWholeTimetableWithoutMoreCalls() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        XCTAssertEqual(schedule.monthMarks.count, 3)
        XCTAssertEqual(service.wholeCalls, 1)
    }

    // MARK: Rooms

    func testARoomIsAskedWithItsBuildingAndTheMapsNameReplacesTheSede() async throws {
        let map = StubMap()
        map.spaces["EC/612"] = .success(ScheduleFixtures.space())
        let schedule = model(servedWeeks(), map)
        let occurrence = ScheduleFixtures.occurrence()
        XCTAssertEqual(schedule.place(of: occurrence), "Sede Principal")
        schedule.open(occurrence)
        XCTAssertEqual(schedule.room, .loading)
        try await settle(schedule)
        XCTAssertEqual(map.asked, ["EC/612"])
        XCTAssertEqual(schedule.room, .ready(ScheduleFixtures.space()))
        XCTAssertEqual(schedule.place(of: occurrence), "Edificio Central")
    }

    func testARoomTheMapDoesNotKnowIsNotOnTheMapYetAndTheSedeStays() async throws {
        let schedule = model(servedWeeks())
        let occurrence = ScheduleFixtures.occurrence()
        schedule.open(occurrence)
        try await settle(schedule)
        XCTAssertEqual(schedule.room, .notOnMap)
        XCTAssertEqual(schedule.place(of: occurrence), "Sede Principal")
    }

    func testAMapThatCannotAnswerIsAFailureNotAMissingRoom() async throws {
        let map = StubMap()
        map.spaces["EC/612"] = .failure(.offline)
        let schedule = model(servedWeeks(), map)
        schedule.open(ScheduleFixtures.occurrence())
        try await settle(schedule)
        XCTAssertEqual(schedule.room, .failed)
    }

    func testAClassWithNoRoomOrNoBuildingNeverAsksTheMap() {
        let map = StubMap()
        let schedule = model(servedWeeks(), map)
        schedule.open(ScheduleFixtures.occurrence(room: nil))
        XCTAssertEqual(schedule.room, .noRoom)
        schedule.open(ScheduleFixtures.occurrence(building: nil))
        XCTAssertEqual(schedule.room, .notMapped)
        XCTAssertTrue(map.asked.isEmpty)
    }

    func testAnAnswerForAClassThatWasClosedIsDropped() async throws {
        let map = StubMap()
        map.spaces["EC/612"] = .success(ScheduleFixtures.space())
        let schedule = model(servedWeeks(), map)
        schedule.open(ScheduleFixtures.occurrence())
        schedule.close()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNil(schedule.openClass)
        XCTAssertTrue(schedule.buildingNames.isEmpty)
    }

    /// Lets the room lookup, a task of the main actor, run to its end.
    private func settle(_ schedule: ScheduleModel) async throws {
        for _ in 0..<50 where schedule.room == .loading {
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
