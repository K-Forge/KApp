import XCTest
@testable import KApp

/// Horario's state: the week, the arrows, the month, and the room of a class from the map.
@MainActor
final class ScheduleModelTests: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    /// Each test gets its own defaults, so the view one chose does not open the next on it.
    private func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "ScheduleModelTests.\(UUID().uuidString)")!
    }

    private func model(
        _ schedule: StubSchedule, _ map: StubMap? = nil, today: String = "2026-09-23", defaults: UserDefaults? = nil
    ) -> ScheduleModel {
        ScheduleModel(
            service: schedule, map: map ?? StubMap(), today: calendar.date(today)!, calendar: calendar,
            defaults: defaults ?? freshDefaults()
        )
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

    func testARefreshThatFailsKeepsTheWeekOnScreenAndSaysSo() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        service.weeks["2026-09-21"] = .failure(.server(status: 500))
        await schedule.reload()
        XCTAssertEqual(schedule.classes(onWeekday: 0).count, 1)
        XCTAssertTrue(schedule.refreshFailed)
        await schedule.next()
        XCTAssertFalse(schedule.refreshFailed)
    }

    func testARefusedRefreshDoesNotKeepTheWeek() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        service.weeks["2026-09-21"] = .failure(.forbidden)
        await schedule.reload()
        XCTAssertEqual(schedule.week, .failed(.forbidden))
        XCTAssertFalse(schedule.refreshFailed)
    }

    func testADayOfTheMonthIsSaidWithItsWeekdayMonthAndClasses() {
        let date = calendar.date("2026-09-21")!
        XCTAssertEqual(ScheduleText.monthDay(date, classes: 2, isToday: true, calendar), "Lunes 21 de septiembre, hoy, 2 clases")
        XCTAssertEqual(ScheduleText.monthDay(date, classes: 0, isToday: false, calendar), "Lunes 21 de septiembre, sin clases")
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

    // MARK: Days, Hoy and the remembered view

    func testSwipingPastSundayOpensNextMondaysWeek() async {
        let service = servedWeeks()
        let schedule = model(service, today: "2026-09-27")
        await schedule.load()
        XCTAssertEqual(schedule.selectedDay, 6)
        await schedule.shiftDay(by: 1)
        XCTAssertEqual(schedule.selectedDay, 0)
        XCTAssertEqual(schedule.weekStart, calendar.date("2026-09-28"))
        XCTAssertEqual(service.weekCalls, ["2026-09-21", "2026-09-28"])
        await schedule.shiftDay(by: -1)
        XCTAssertEqual(schedule.selectedDay, 6)
        XCTAssertEqual(schedule.weekStart, calendar.date("2026-09-21"))
    }

    func testSwipingInsideTheWeekReadsNothingMore() async {
        let service = servedWeeks()
        let schedule = model(service)
        await schedule.load()
        await schedule.shiftDay(by: 1)
        XCTAssertEqual(schedule.selectedDay, 3)
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
    }

    func testHoyBringsBackTodayFromAnotherWeekAndOnlyThenIsHidden() async {
        let schedule = model(servedWeeks())
        await schedule.load()
        XCTAssertTrue(schedule.isOnToday)
        await schedule.shiftDay(by: 7)
        XCTAssertFalse(schedule.isOnToday)
        await schedule.goToToday()
        XCTAssertTrue(schedule.isOnToday)
        XCTAssertEqual(schedule.selectedDate, calendar.date("2026-09-23"))
    }

    func testHoyInTheMonthViewIsTodaysMonth() async {
        let schedule = model(servedWeeks())
        await schedule.load()
        schedule.show(.month)
        XCTAssertTrue(schedule.isOnToday)
        await schedule.next()
        XCTAssertFalse(schedule.isOnToday)
        await schedule.goToToday()
        XCTAssertTrue(schedule.isOnToday)
    }

    func testTheChosenViewIsRememberedAndAnUnknownOneIsIgnored() {
        let defaults = freshDefaults()
        model(StubSchedule(), defaults: defaults).show(.week)
        XCTAssertEqual(model(StubSchedule(), defaults: defaults).view, .week)
        defaults.set("holograma", forKey: ScheduleModel.viewKey)
        XCTAssertEqual(model(StubSchedule(), defaults: defaults).view, .day)
    }

    func testInTwoDaysTheWeekendPairSwipesToMondayAndBackToFriday() async {
        let service = servedWeeks()
        let schedule = model(service, today: "2026-09-26")  // Saturday
        await schedule.load()
        schedule.show(.twoDays)
        XCTAssertEqual(schedule.selectedDay, 5)
        await schedule.swipe(by: 1)
        XCTAssertEqual(schedule.selectedDate, calendar.date("2026-09-28"), "Monday of the next week")
        XCTAssertEqual(service.weekCalls, ["2026-09-21", "2026-09-28"])
        await schedule.swipe(by: -1)
        // From Monday, one day back is Sunday: the pair is the weekend again.
        XCTAssertEqual(schedule.selectedDay, 6)
        await schedule.swipe(by: -1)
        XCTAssertEqual(schedule.selectedDate, calendar.date("2026-09-25"), "Friday")
    }

    func testInTwoDaysAWeekdayStillMovesOneDay() async {
        let schedule = model(servedWeeks())
        await schedule.load()
        schedule.show(.twoDays)
        await schedule.swipe(by: 1)
        XCTAssertEqual(schedule.selectedDay, 3)
    }

    func testTheDayViewStillMovesOneDayFromTheWeekend() async {
        let schedule = model(servedWeeks(), today: "2026-09-26")
        await schedule.load()
        await schedule.swipe(by: 1)
        XCTAssertEqual(schedule.selectedDay, 6)
    }

    func testAnEmptyDayOfAWeekWithClassesIsSaidToBeEmpty() async {
        let schedule = model(servedWeeks())  // classes on Monday only
        await schedule.load()
        XCTAssertEqual(schedule.emptyDays(among: [0, 1]), [1])
        XCTAssertEqual(schedule.emptyDays(among: [2, 3]), [2, 3])
        XCTAssertEqual(schedule.emptyDays(among: [0]), [])
    }

    func testNoDayIsCalledEmptyBeforeTheWeekIsRead() {
        let schedule = model(servedWeeks())
        XCTAssertEqual(schedule.emptyDays(among: [0, 1, 2]), [])
    }
}
