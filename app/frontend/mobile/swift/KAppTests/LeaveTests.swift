import Foundation
import XCTest
@testable import KApp

@MainActor
final class LeaveTests: XCTestCase {

    private func lesson(_ start: String, _ end: String, building: String? = "EC", room: String? = "405") -> ClassOccurrence {
        ScheduleFixtures.occurrence(room: room, building: building, start: start, end: end)
    }

    // MARK: who the class before is

    func testThePreviousClassInAnotherBuildingIsTheOneRightBefore() {
        let before = lesson("08:00", "10:00", building: "MU", room: "P2-A")
        let target = lesson("10:30", "12:00")
        XCTAssertEqual(Leave.previousInOtherBuilding([target, before], target), before)
    }

    func testTheSameBuildingMissingBuildingsAndLongGapsSayNothing() {
        let target = lesson("10:30", "12:00")
        XCTAssertNil(Leave.previousInOtherBuilding([lesson("08:00", "10:00"), target], target), "same building")
        XCTAssertNil(Leave.previousInOtherBuilding([lesson("08:00", "10:00", building: nil), target], target), "unknown building before")
        XCTAssertNil(Leave.previousInOtherBuilding([lesson("08:00", "10:00", building: "MU"), lesson("10:30", "12:00", building: nil)], lesson("10:30", "12:00", building: nil)), "unknown building of the target")
        XCTAssertNil(Leave.previousInOtherBuilding([lesson("06:00", "07:00", building: "MU"), target], target), "more than 90 minutes: nobody knows where the person is")
        XCTAssertNotNil(Leave.previousInOtherBuilding([lesson("07:30", "09:00", building: "MU"), target], target), "exactly 90 minutes still counts")
        XCTAssertNil(Leave.previousInOtherBuilding([target], target), "nothing before")
    }

    func testOnlyTheClassRightBeforeCountsNotAnEarlierOne() {
        let earlier = lesson("06:00", "07:30", building: "MU")
        let right = lesson("08:00", "10:00", building: "EC")
        let target = lesson("10:30", "12:00")
        XCTAssertNil(Leave.previousInOtherBuilding([earlier, right, target], target))
    }

    // MARK: what is said

    func testItSaysTheLimitAndNeverAnArrivalTime() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = lesson("10:30", "12:00")
        let advice = Leave.advice(previous: previous, target: target, walkMinutes: 4, nowMinute: 9 * 60)
        XCTAssertEqual(advice, .at(minute: 10 * 60 + 26, walkMinutes: 4))
        XCTAssertEqual(Leave.text(advice!), "Sal antes de las 10:26: son unos 4 min a pie hasta el edificio, sin contar el trayecto adentro.")
    }

    func testOnceTheLimitHasPassedNothingIsSaid() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = lesson("10:30", "12:00")
        XCTAssertNil(Leave.advice(previous: previous, target: target, walkMinutes: 4, nowMinute: 10 * 60 + 26))
    }

    func testAShortGapIsLikelyLateNeverAVerdict() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = lesson("10:10", "12:00")
        let advice = Leave.advice(previous: previous, target: target, walkMinutes: 15, nowMinute: 0)
        XCTAssertEqual(advice, .notEnoughTime(gapMinutes: 10, walkMinutes: 15))
        let text = Leave.text(advice!)
        XCTAssertEqual(text, "Entre las dos clases hay 10 min y solo caminar hasta el otro edificio toma unos 15 min: es probable que llegues tarde.")
        XCTAssertFalse(text.contains("no llegarás"))
    }

    func testAGapEqualToTheWalkIsEnough() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = lesson("10:15", "12:00")
        guard case .at? = Leave.advice(previous: previous, target: target, walkMinutes: 15, nowMinute: 0) else { return XCTFail("a gap equal to the walk is not a warning") }
    }

    // MARK: Horario's warnings

    func testWarningsNeedAWalkAndAShortGap() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = lesson("10:10", "12:00")
        let day = [previous, target]
        let key = Leave.key(previous, target)!
        XCTAssertEqual(Leave.warnings(day, walks: [key: 15]).map(\.gapMinutes), [10])
        XCTAssertTrue(Leave.warnings(day, walks: [:]).isEmpty, "no walk read, no warning")
        XCTAssertTrue(Leave.warnings(day, walks: [key: 10]).isEmpty, "a gap equal to the walk says nothing")
        XCTAssertTrue(Leave.warnings(day, walks: [key: 5]).isEmpty)
    }

    func testTheWarningNamesTheClassItIsAbout() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = ScheduleFixtures.occurrence(room: "405", building: "EC", start: "10:10", end: "12:00", course: "REDES")
        let warning = Leave.warnings([previous, target], walks: [Leave.key(previous, target)!: 15])[0]
        XCTAssertEqual(warning.text, "Antes de REDES: Entre las dos clases hay 10 min y solo caminar hasta el otro edificio toma unos 15 min: es probable que llegues tarde.")
    }

    func testHorarioKnowsTodayByItsClockAcrossMidnight() async {
        let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)
        var now = calendar.date("2026-09-21")!.addingTimeInterval(23 * 3600 + 50 * 60)
        let model = ScheduleModel(service: StubSchedule(), map: StubMap(), today: now, calendar: calendar, clock: { now })
        XCTAssertEqual(model.nowMinute(onWeekday: 0), 23 * 60 + 50, "Monday is today")
        XCTAssertNil(model.nowMinute(onWeekday: 1))
        now = now.addingTimeInterval(20 * 60)   // past midnight; `today` was not renewed
        XCTAssertNil(model.nowMinute(onWeekday: 0), "Monday is no longer today")
        XCTAssertEqual(model.nowMinute(onWeekday: 1), 10, "Tuesday is, at 00:10")
    }

    func testTodayAClassThatAlreadyStartedGetsNoWarning() {
        let previous = lesson("08:00", "10:00", building: "MU")
        let target = lesson("10:10", "12:00")
        let key = Leave.key(previous, target)!
        XCTAssertTrue(Leave.warnings([previous, target], walks: [key: 15], nowMinute: 10 * 60 + 10).isEmpty)
        XCTAssertEqual(Leave.warnings([previous, target], walks: [key: 15], nowMinute: 9 * 60).count, 1)
    }

    func testTheKeyNeedsBothBuildingsAndTheRoom() {
        let previous = lesson("08:00", "10:00", building: "MU")
        XCTAssertEqual(Leave.key(previous, lesson("10:30", "12:00")), "MU>EC/405")
        XCTAssertNil(Leave.key(previous, lesson("10:30", "12:00", room: nil)))
        XCTAssertNil(Leave.key(previous, lesson("10:30", "12:00", building: nil)))
    }

    // MARK: asking the map

    private final class Counting: MapService {
        var answer: Result<Walk?, APIError>
        private(set) var asked: [String] = []
        init(_ answer: Result<Walk?, APIError>) { self.answer = answer }
        func walk(from building: String, to room: String, building target: String) async throws -> Walk? {
            asked.append("\(building)>\(target)/\(room)")
            return try answer.get()
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func buildings() async throws -> [Building] { [] }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    }

    func testTheMapIsAskedOncePerPairAndTheWalkIsKept() async {
        let map = Counting(.success(Walk(metres: 300, minutes: 4)))
        let walks = Walks(map: map)
        let day = [lesson("08:00", "10:00", building: "MU"), lesson("10:30", "12:00")]
        await walks.ensure(day: day)
        await walks.ensure(day: day)
        XCTAssertEqual(map.asked, ["MU>EC/405"])
        XCTAssertEqual(walks.minutes["MU>EC/405"], 4)
    }

    func testAMapWithoutWalkOrThatFailsLeavesNothingAndAsksAgainLater() async {
        let none = Counting(.success(nil))
        let walks = Walks(map: none)
        let day = [lesson("08:00", "10:00", building: "MU"), lesson("10:30", "12:00")]
        await walks.ensure(day: day)
        XCTAssertTrue(walks.minutes.isEmpty)

        let offline = Counting(.failure(.offline))
        let again = Walks(map: offline)
        await again.ensure(day: day)
        await again.ensure(day: day)
        XCTAssertTrue(again.minutes.isEmpty)
        XCTAssertEqual(offline.asked.count, 2, "a failed answer is asked again, not remembered as 'no walk'")
    }

    func testADayInOneBuildingAsksNothing() async {
        let map = Counting(.success(Walk(metres: 1, minutes: 1)))
        await Walks(map: map).ensure(day: [lesson("08:00", "10:00"), lesson("10:30", "12:00")])
        XCTAssertTrue(map.asked.isEmpty)
    }
}
