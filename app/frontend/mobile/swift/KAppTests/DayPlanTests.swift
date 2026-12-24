import XCTest
@testable import KApp

/// Inicio's day: what is next, what is over, and the gaps between classes.
final class DayPlanTests: XCTestCase {

    private func lesson(_ start: String, _ end: String, name: String = "X") -> ClassOccurrence {
        var base = ScheduleFixtures.occurrence(start: start, end: end)
        base = ClassOccurrence(
            sectionCode: name, sinuCode: base.sinuCode, pensumItemCode: nil, courseName: name, group: "1",
            professor: "", startTime: start, endTime: end, blocks: 1, sede: "", buildingCode: nil, room: nil,
            color: "#539392"
        )
        return base
    }

    private let morning = [("A", "08:00", "10:00"), ("B", "12:00", "14:00"), ("C", "18:15", "20:30")]
        .map { ClassOccurrence(
            sectionCode: $0.0, sinuCode: "1", pensumItemCode: nil, courseName: $0.0, group: "1", professor: "",
            startTime: $0.1, endTime: $0.2, blocks: 1, sede: "", buildingCode: nil, room: nil, color: "#539392"
        ) }

    private func minute(_ text: String) -> Int { Clock.minutes(text)! }

    func testBeforeTheFirstClassTheNextOneCountsDown() {
        let plan = DayPlan(classes: morning, minute: minute("07:20"))
        guard case .upcoming(let next, let startsIn) = plan.focus else { return XCTFail("\(plan.focus)") }
        XCTAssertEqual(next.courseName, "A")
        XCTAssertEqual(startsIn, 40)
    }

    func testDuringAClassItSaysWhenItEnds() {
        let plan = DayPlan(classes: morning, minute: minute("08:30"))
        XCTAssertEqual(plan.focus, .current(morning[0], endsAt: "10:00"))
    }

    func testBetweenClassesTheNextOneIsFocusedAndThePastOneIsFinished() {
        let plan = DayPlan(classes: morning, minute: minute("10:30"))
        XCTAssertEqual(plan.focus, .upcoming(morning[1], startsIn: 90))
        XCTAssertEqual(plan.items[0], .lesson(morning[0], .finished))
        XCTAssertEqual(plan.items[1], .gap(minutes: 120))
        XCTAssertEqual(plan.items[2], .lesson(morning[1], .upcoming))
    }

    func testAfterTheLastClassTheDayIsDone() {
        let plan = DayPlan(classes: morning, minute: minute("21:00"))
        XCTAssertEqual(plan.focus, .allDone)
        XCTAssertTrue(plan.items.allSatisfy { if case .lesson(_, .finished) = $0 { true } else if case .gap = $0 { true } else { false } })
    }

    func testAClassIsOverTheMinuteItEnds() {
        XCTAssertEqual(DayPlan(classes: morning, minute: minute("10:00")).items[0], .lesson(morning[0], .finished))
        XCTAssertEqual(DayPlan(classes: morning, minute: minute("08:00")).items[0], .lesson(morning[0], .current))
    }

    func testNoClassesIsSaidAsSuch() {
        let plan = DayPlan(classes: [], minute: 600)
        XCTAssertEqual(plan.focus, .noClasses)
        XCTAssertTrue(plan.items.isEmpty)
    }

    func testBackToBackClassesLeaveNoGap() {
        let plan = DayPlan(classes: [lesson("08:00", "10:00", name: "A"), lesson("10:00", "12:00", name: "B")], minute: 0)
        XCTAssertEqual(plan.items.count, 2)
    }

    func testOverlappingClassesLeaveNoGapAndTheLongerOneCoversTheShorter() {
        let long = lesson("08:00", "12:00", name: "Long")
        let short = lesson("09:00", "10:00", name: "Short")
        let after = lesson("11:00", "12:30", name: "After")
        let late = lesson("13:00", "14:00", name: "Late")
        let plan = DayPlan(classes: [late, short, after, long], minute: minute("09:30"))
        let gaps = plan.items.compactMap { item -> Int? in if case .gap(let m) = item { m } else { nil } }
        XCTAssertEqual(gaps, [30], "the only free time is 12:30 to 13:00")
        // Both classes running at 09:30 are current; the focus is the one that started first.
        XCTAssertEqual(plan.focus, .current(long, endsAt: "12:00"))
    }

    func testMidnightIsTheStartOfTheDay() {
        let early = lesson("00:30", "01:30", name: "Early")
        XCTAssertEqual(DayPlan(classes: [early], minute: 0).focus, .upcoming(early, startsIn: 30))
        XCTAssertEqual(DayPlan(classes: [early], minute: 23 * 60 + 59).focus, .allDone)
    }

    func testClockReadsOnlyRealTimes() {
        XCTAssertEqual(Clock.minutes("18:15"), 1095)
        XCTAssertNil(Clock.minutes("24:00"))
        XCTAssertNil(Clock.minutes("18"))
        XCTAssertNil(Clock.minutes("18:75"))
    }

    func testDurationsReadAsAPersonWouldSayThem() {
        XCTAssertEqual(Clock.duration(1), "1 minuto")
        XCTAssertEqual(Clock.duration(40), "40 minutos")
        XCTAssertEqual(Clock.duration(60), "1 hora")
        XCTAssertEqual(Clock.duration(75), "1 hora y 15 minutos")
        XCTAssertEqual(Clock.duration(120), "2 horas")
        XCTAssertEqual(Clock.duration(121), "2 horas y 1 minuto")
    }
}
