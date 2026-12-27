import XCTest
@testable import KApp

/// Inicio's "what now?" (#496): from what was read and an injected clock, never the device's.
final class NowModelTests: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    /// A Monday in September 2026.
    private func at(_ hour: Int, _ minute: Int, day: Int = 21) -> Date {
        calendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private func lesson(_ name: String, _ start: String, _ end: String, room: String? = "612") -> ClassOccurrence {
        ScheduleFixtures.occurrence(room: room, start: start, end: end, course: name)
    }

    /// The week of `day`, with `classes` on `day` and `others` on the days after it (as offsets).
    private func weeks(_ classes: [ClassOccurrence], day: Int = 21, readOn: Int? = nil, others: [Int: [ClassOccurrence]] = [:]) -> HomeWeeks {
        let anchor = at(12, 0, day: day)
        let start = calendar.startOfWeek(anchor)
        var days: [String: [ClassOccurrence]] = [:]
        days[WeekAgenda.dayKeys[calendar.weekdayIndex(anchor)]] = classes
        for (offset, list) in others {
            days[WeekAgenda.dayKeys[calendar.weekdayIndex(calendar.adding(days: offset, to: anchor))]] = list
        }
        let agenda = WeekAgenda(
            weekStart: calendar.text(start), weekEnd: calendar.text(calendar.adding(days: 6, to: start)), days: days
        )
        return HomeWeeks(today: agenda, following: nil, readAt: at(7, 0, day: readOn ?? day))
    }

    private let databases = ScheduleFixtures.occurrence(start: "08:00", end: "10:00", course: "Bases de Datos")
    private let statistics = ScheduleFixtures.occurrence(start: "11:00", end: "13:00", course: "Estadística")
    private let networks = ScheduleFixtures.occurrence(start: "14:00", end: "16:00", course: "Redes II")
    private var day: [ClassOccurrence] { [databases, statistics, networks] }

    private func state(_ hour: Int, _ minute: Int, _ weeks: HomeWeeks?, events: [NowEvent] = [], walk: Int? = nil) -> NowState {
        NowModel.state(weeks: weeks, now: at(hour, minute), calendar: calendar, events: events, walk: { _ in walk })
    }

    // MARK: - The edges of a class

    func testOneMinuteBeforeAClassItStartsInOneMinute() {
        guard case .startingSoon(let next, let startsIn, _, _, _, _) = state(7, 59, weeks(day)) else { return XCTFail() }
        XCTAssertEqual(next, databases)
        XCTAssertEqual(startsIn, 1)
    }

    func testTheExactStartIsAlreadyTheClass() {
        guard case .inClass(let current, let left, let progress, _, _) = state(8, 0, weeks(day)) else { return XCTFail() }
        XCTAssertEqual(current, databases)
        XCTAssertEqual(left, 120)
        XCTAssertEqual(progress, 0)
    }

    func testOneMinuteBeforeTheEndOneMinuteIsLeft() {
        guard case .inClass(_, let left, _, _, _) = state(9, 59, weeks(day)) else { return XCTFail() }
        XCTAssertEqual(left, 1)
    }

    func testTheExactEndIsNoLongerTheClass() {
        guard case .free(let next, let minutes) = state(10, 0, weeks(day)) else { return XCTFail("\(state(10, 0, weeks(day)))") }
        XCTAssertEqual(next, statistics)
        XCTAssertEqual(minutes, 60)
    }

    func testProgressRunsFromZeroToOne() {
        guard case .inClass(_, _, let progress, _, _) = state(9, 0, weeks(day)) else { return XCTFail() }
        XCTAssertEqual(progress, 0.5, accuracy: 0.0001)
    }

    // MARK: - Between classes

    func testAGapBetweenClassesIsFreeTimeUntilTheNext() {
        guard case .free(let next, let minutes) = state(10, 10, weeks(day)) else { return XCTFail() }
        XCTAssertEqual(next, statistics)
        XCTAssertEqual(minutes, 50)
    }

    func testThirtyMinutesBeforeIsTheStartOfTheLeaveWindowAndThirtyOneIsNot() {
        guard case .startingSoon(_, let startsIn, _, _, let progress, _) = state(10, 30, weeks(day)) else { return XCTFail("\(state(10, 30, weeks(day)))") }
        XCTAssertEqual(startsIn, 30)
        XCTAssertEqual(progress, 0, accuracy: 0.0001)
        guard case .free = state(10, 29, weeks(day)) else { return XCTFail() }
    }

    func testBackToBackClassesGoStraightToTheNext() {
        let first = lesson("A", "08:00", "10:00"), second = lesson("B", "10:00", "12:00")
        guard case .inClass(let before, let left, _, _, _) = state(9, 59, weeks([first, second])) else { return XCTFail() }
        XCTAssertEqual(before, first)
        XCTAssertEqual(left, 1)
        guard case .inClass(let current, _, _, _, _) = state(10, 0, weeks([first, second])) else { return XCTFail() }
        XCTAssertEqual(current, second)
    }

    // MARK: - Leaving

    func testWithTheWalkReadItSaysWhenToLeave() {
        guard case .startingSoon(_, let startsIn, let leaveIn, let walk, _, _) = state(10, 40, weeks(day), walk: 4) else { return XCTFail() }
        XCTAssertEqual(startsIn, 20)
        XCTAssertEqual(walk, 4)
        XCTAssertEqual(leaveIn, 16)
    }

    func testWithTheWalkLongerThanTheTimeLeftItIsLeaveNow() {
        guard case .startingSoon(_, _, let leaveIn, _, _, _) = state(10, 58, weeks(day), walk: 6) else { return XCTFail() }
        XCTAssertEqual(leaveIn, 0)
    }

    func testWithoutTheWalkNothingIsSaidAboutLeaving() {
        guard case .startingSoon(_, _, let leaveIn, let walk, _, _) = state(10, 40, weeks(day)) else { return XCTFail() }
        XCTAssertNil(leaveIn)
        XCTAssertNil(walk)
    }

    // MARK: - The end of the day and days without classes

    func testAfterTheLastClassTheDayIsDone() {
        XCTAssertEqual(state(16, 0, weeks(day)), .doneForToday(next: nil))
        XCTAssertEqual(state(23, 59, weeks(day)), .doneForToday(next: nil))
    }

    func testTheDayIsDoneButTomorrowIsKnownIfItWasRead() {
        let tomorrow = [lesson("Redes II", "07:00", "09:00")]
        let read = weeks(day, others: [1: tomorrow])
        guard case .doneForToday(let next) = state(20, 0, read) else { return XCTFail() }
        XCTAssertEqual(next?.classes, tomorrow)
        XCTAssertTrue(calendar.isSameDay(next!.date, at(0, 0, day: 22)))
    }

    func testADayWithNoClassesThatWasReadSaysSo() {
        XCTAssertEqual(state(12, 0, weeks([])), .noClassesToday(next: nil))
    }

    // MARK: - What was not read

    func testNothingReadIsUnknownNotNoClasses() {
        XCTAssertEqual(state(12, 0, nil), .unknown)
    }

    func testAWeekOtherThanTheOneReadIsUnknown() {
        // Read on Monday the 14th for its own week, asked on Monday the 21st.
        let old = weeks(day, day: 14, readOn: 21)
        XCTAssertEqual(state(12, 0, old), .unknown, "the week of today was never read")
    }

    func testAReadingOfAnotherDayIsUnknown() {
        XCTAssertEqual(state(12, 0, weeks(day, readOn: 20)), .unknown)
    }

    func testJustAfterMidnightYesterdaysReadingIsUnknown() {
        XCTAssertEqual(state(0, 0, weeks(day, readOn: 20)), .unknown)
        XCTAssertEqual(state(0, 1, weeks(day, readOn: 20)), .unknown)
    }

    func testMidnightOfTheDayItWasReadIsTheStartOfTheDay() {
        let early = [lesson("Early", "00:30", "01:30")]
        guard case .startingSoon(_, let startsIn, _, _, _, _) = state(0, 0, weeks(early)) else { return XCTFail() }
        XCTAssertEqual(startsIn, 30)
    }

    func testClassesWithTimesThatCannotBeReadAreNotInventedAHour() {
        let broken = lesson("Broken", "??", "10:00")
        XCTAssertEqual(state(12, 0, weeks([broken])), .unknown)
        guard case .inClass(let current, _, _, _, _) = state(8, 30, weeks([broken, databases])) else { return XCTFail() }
        XCTAssertEqual(current, databases)
    }

    func testADayWhereNoHourCanBeReadNeverSaysThereAreNoClasses() {
        let broken = [lesson("A", "??", "10:00"), lesson("B", "", "12:00")]
        let now = calendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: 12))!
        let text = NowText.make(state(12, 0, weeks(broken)), now: now, calendar: calendar) { _ in "" }
        XCTAssertEqual(text.headline, NowText.unknownHeadline)
    }

    // MARK: - Events

    private let fair = NowEvent(name: "Feria de clubes", startMinute: 13 * 60, endMinute: 15 * 60 + 30, place: "Edificio Central")

    func testAnEventOnItsOwnIsWhatIsHappeningWhenThereIsNoClass() {
        guard case .inEvent(let event, let left, let progress, _) = state(13, 15, weeks(day), events: [fair]) else { return XCTFail("\(state(13, 15, weeks(day), events: [fair]))") }
        XCTAssertEqual(event, fair)
        XCTAssertEqual(left, 135)
        XCTAssertEqual(progress, 15.0 / 150.0, accuracy: 0.0001)
    }

    func testAnEventThatCoincidesWithAClassIsBesideTheClassNotInsteadOfIt() {
        guard case .inClass(let current, _, _, let event, _) = state(11, 30, weeks(day), events: [NowEvent(name: "Feria", startMinute: 11 * 60, endMinute: 12 * 60, place: nil)]) else { return XCTFail() }
        XCTAssertEqual(current, statistics)
        XCTAssertEqual(event?.name, "Feria")
    }

    func testAnEventDuringTheLeaveWindowIsBesideIt() {
        guard case .startingSoon(_, _, _, _, _, let event) = state(13, 40, weeks(day), events: [fair]) else { return XCTFail() }
        XCTAssertEqual(event, fair)
    }

    func testAnEventIsOnFromItsFirstMinuteAndOverAtItsLast() {
        XCTAssertEqual(state(12, 59, weeks([databases]), events: [fair]), .doneForToday(next: nil), "before the event there is no class and nothing on")
        guard case .inEvent = state(13, 0, weeks([databases]), events: [fair]) else { return XCTFail() }
        XCTAssertEqual(state(15, 30, weeks([databases]), events: [fair]), .doneForToday(next: nil))
    }

    func testNoEventsReadMeansNoneIsMentioned() {
        guard case .inClass(_, _, _, let event, _) = state(9, 0, weeks(day)) else { return XCTFail() }
        XCTAssertNil(event)
    }

    func testAnEventOnADayNothingWasReadIsNotSaid() {
        XCTAssertEqual(state(13, 15, nil, events: [fair]), .unknown)
    }

    // MARK: - What cannot be read, and what comes after

    func testAnUnreadableClassAndAFinishedOneAreNotADoneDay() {
        let broken = lesson("Broken", "??", "10:00")
        XCTAssertEqual(state(11, 0, weeks([databases, broken])), .unknown, "the broken one may still be ahead")
    }

    func testAnUnreadableClassAndAFutureOneSayTheFutureOne() {
        let broken = lesson("Broken", "??", "10:00")
        guard case .free(let next, _) = state(9, 0, weeks([broken, statistics])) else { return XCTFail() }
        XCTAssertEqual(next, statistics)
    }

    func testDuringAClassTheNextOneIsKnown() {
        guard case .inClass(_, _, _, _, let next) = state(9, 0, weeks(day)) else { return XCTFail() }
        XCTAssertEqual(next, statistics)
        guard case .inClass(_, _, _, _, let none) = state(15, 0, weeks(day)) else { return XCTFail() }
        XCTAssertNil(none, "the last class of the day has no next")
    }

    func testAnEventDoesNotHideTheNextClass() {
        // The fair is from 13:00 to 15:30 and Redes II at 14:00: at 13:15 the class is still named.
        guard case .inEvent(_, _, _, let next) = state(13, 15, weeks(day), events: [fair]) else { return XCTFail() }
        XCTAssertEqual(next, networks)
    }

    func testAnEventWithNoClassAfterItHasNoNext() {
        guard case .inEvent(_, _, _, let next) = state(13, 15, weeks([databases]), events: [fair]) else { return XCTFail() }
        XCTAssertNil(next)
    }
}
