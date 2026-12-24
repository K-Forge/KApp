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

    func testTheNextWeekIsReadWhenNothingIsLeftAfterToday() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [ScheduleFixtures.occurrence()]))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21").addingTimeInterval(3600))
        // Monday's class is today and nothing comes after it this week: the next week is read.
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

    func testTheNextWeekIsNotReadWhenThisOneStillHasADayLeft() async {
        let service = StubSchedule()
        var days = Dictionary(uniqueKeysWithValues: WeekAgenda.dayKeys.map { ($0, [ClassOccurrence]()) })
        days["TUESDAY"] = [ScheduleFixtures.occurrence()]
        service.weeks["2026-09-21"] = .success(WeekAgenda(weekStart: "2026-09-21", weekEnd: "2026-09-27", days: days))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
    }

    func testAWeekThatWasNeverReadIsNotKnownToBeEmpty() async {
        let service = StubSchedule()
        service.weeks["2026-09-23"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27"))
        service.weeks["2026-09-28"] = .success(ScheduleFixtures.week(start: "2026-09-28", end: "2026-10-04"))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-23"))
        guard case .loaded(let weeks) = model.weeks else { return XCTFail("\(model.weeks)") }
        // Read: empty, and that is known.
        XCTAssertEqual(weeks.classes(on: at("2026-09-23"), calendar: calendar), [])
        // Not read: unknown. The app left open past the end of the week must not say "no classes".
        XCTAssertNil(weeks.classes(on: at("2026-10-12"), calendar: calendar))
    }

    func testAFailedNextWeekIsNotPassedOffAsNoClasses() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27"))
        service.weeks["2026-09-28"] = .failure(.offline)
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        guard case .loaded(let weeks) = model.weeks else { return XCTFail("\(model.weeks)") }
        XCTAssertFalse(weeks.knowsNextWeek(after: at("2026-09-21"), calendar: calendar))
        XCTAssertNil(weeks.upcoming(after: at("2026-09-21"), calendar: calendar))
    }

    func testAnEmptyNextWeekThatWasReadIsKnownToBeEmpty() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27"))
        service.weeks["2026-09-28"] = .success(ScheduleFixtures.week(start: "2026-09-28", end: "2026-10-04"))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        guard case .loaded(let weeks) = model.weeks else { return XCTFail("\(model.weeks)") }
        XCTAssertTrue(weeks.knowsNextWeek(after: at("2026-09-21"), calendar: calendar))
        XCTAssertNil(weeks.upcoming(after: at("2026-09-21"), calendar: calendar))
    }

    /// Leaving the tab cancels the read, and APIClient reports a cancelled request as `offline`.
    func testALeftTabDoesNotTurnTheReadIntoAFailure() async {
        let slow = SlowSchedule()
        let model = HomeModel(service: slow, calendar: calendar)
        let task = Task { await model.load(now: at("2026-09-21")) }
        try? await Task.sleep(nanoseconds: 20_000_000)
        task.cancel()
        await task.value
        XCTAssertEqual(model.weeks, .loading)
        XCTAssertFalse(model.isStale)
    }

    func testALeftTabKeepsWhatWasReadAndDoesNotMarkItOld() async {
        let service = FlakySchedule(week: ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [ScheduleFixtures.occurrence()]))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        service.slow = true
        let task = Task { await model.load(now: at("2026-09-21")) }
        try? await Task.sleep(nanoseconds: 20_000_000)
        task.cancel()
        await task.value
        XCTAssertFalse(model.isStale)
        guard case .loaded = model.weeks else { return XCTFail("the reading must stay") }
    }
}

    /// Monday has a class on Friday, so the next week is never read; on Friday, offline, the card cannot claim it is empty.
    func testNothingIsClaimedAboutNextWeekWhenItWasNeverRead() async {
        let service = StubSchedule()
        var days = Dictionary(uniqueKeysWithValues: WeekAgenda.dayKeys.map { ($0, [ClassOccurrence]()) })
        days["FRIDAY"] = [ScheduleFixtures.occurrence()]
        service.weeks["2026-09-21"] = .success(WeekAgenda(weekStart: "2026-09-21", weekEnd: "2026-09-27", days: days))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        guard case .loaded(let weeks) = model.weeks else { return XCTFail("\(model.weeks)") }
        XCTAssertEqual(service.weekCalls, ["2026-09-21"])
        // Friday: nothing after it is known, and next week was not read.
        XCTAssertNil(weeks.upcoming(after: at("2026-09-25"), calendar: calendar))
        XCTAssertFalse(weeks.knowsNextWeek(after: at("2026-09-25"), calendar: calendar))
    }

    func testNoTimetableForNextWeekIsKnownToBeEmpty() async {
        let service = StubSchedule()
        service.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27"))
        let model = HomeModel(service: service, calendar: calendar)
        await model.load(now: at("2026-09-21"))
        guard case .loaded(let weeks) = model.weeks else { return XCTFail("\(model.weeks)") }
        XCTAssertTrue(weeks.knowsNextWeek(after: at("2026-09-21"), calendar: calendar))
    }
}

/// A service that is slow, and that fails with `offline` when it is finally answered, as APIClient does for a cancelled request.
final class SlowSchedule: ScheduleService, @unchecked Sendable {
    func mySchedule() async throws -> Schedule { throw APIError.offline }
    func week(containing date: String) async throws -> WeekAgenda {
        try? await Task.sleep(nanoseconds: 200_000_000)
        throw APIError.offline
    }
}

/// Answers once, then is slow and fails with `offline`.
final class FlakySchedule: ScheduleService, @unchecked Sendable {
    let week: WeekAgenda
    var slow = false
    init(week: WeekAgenda) { self.week = week }
    func mySchedule() async throws -> Schedule { throw APIError.offline }
    func week(containing date: String) async throws -> WeekAgenda {
        if slow {
            try? await Task.sleep(nanoseconds: 200_000_000)
            throw APIError.offline
        }
        return week
    }
}