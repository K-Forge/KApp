import XCTest
@testable import KAppDemo

final class DemoWeekTests: XCTestCase {

    private func week(_ date: String?) throws -> [String: Any] {
        let example = try XCTUnwrap(DemoFixtures.files.read("get/api/schedule/me/week.json"))
        let data = try XCTUnwrap(DemoWeek.answer(example: example, containing: date))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testTheNextWeekHasItsOwnDatesAndTheSameClasses() throws {
        let next = try week("2026-09-30")
        XCTAssertEqual(next["weekStart"] as? String, "2026-09-28")
        XCTAssertEqual(next["weekEnd"] as? String, "2026-10-04")
        let monday = try XCTUnwrap((next["days"] as? [String: Any])?["MONDAY"] as? [[String: Any]])
        XCTAssertEqual(monday.count, 2)
    }

    func testAnyDayOfTheWeekGivesTheSameMondayToSunday() throws {
        for day in ["2026-09-21", "2026-09-24", "2026-09-27"] {
            let current = try week(day)
            XCTAssertEqual(current["weekStart"] as? String, "2026-09-21", day)
            XCTAssertEqual(current["weekEnd"] as? String, "2026-09-27", day)
        }
    }

    func testAWeekAcrossTheNewYearAndALeapDay() throws {
        XCTAssertEqual(try week("2026-12-31")["weekStart"] as? String, "2026-12-28")
        XCTAssertEqual(try week("2026-12-31")["weekEnd"] as? String, "2027-01-03")
        XCTAssertEqual(try week("2028-02-29")["weekStart"] as? String, "2028-02-28")
    }

    func testAnythingThatIsNotADateIsNotAnswered() throws {
        let example = try XCTUnwrap(DemoFixtures.files.read("get/api/schedule/me/week.json"))
        XCTAssertNil(DemoWeek.answer(example: example, containing: nil))
        XCTAssertNil(DemoWeek.answer(example: example, containing: "tomorrow"))
    }

    func testTheBackendAnswersTheWeekAskedFor() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        let answer = await backend.answer(DemoFixtures.request("GET", "api/schedule/me/week", query: ["date": "2026-10-07"]))
        XCTAssertEqual(answer.status, 200)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: answer.body) as? [String: Any])
        XCTAssertEqual(json["weekStart"] as? String, "2026-10-05")
    }
}
