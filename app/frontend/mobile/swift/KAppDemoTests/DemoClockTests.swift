import XCTest
@testable import KAppDemo

final class DemoClockTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        return calendar
    }

    override func tearDown() {
        AppClock.offset = 0
    }

    func testTheDemoOpensOnMondayThe21stOfSeptember2026AtFourteenToSix() {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: DemoClock.start(calendar: calendar))
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.weekday], [2026, 9, 21, 17, 46, 2])
    }

    func testTheAppsTimeStartsThereWhateverTheDeviceSays() {
        let phone = Date(timeIntervalSince1970: 1_800_000_000)  // another day altogether
        DemoClock.install(at: phone, calendar: calendar)
        XCTAssertEqual(AppClock.at(phone), DemoClock.start(calendar: calendar))
    }

    func testItMovesLikeAClockFromThere() {
        let phone = Date()
        DemoClock.install(at: phone, calendar: calendar)
        XCTAssertEqual(AppClock.at(phone.addingTimeInterval(600)), DemoClock.start(calendar: calendar).addingTimeInterval(600))
    }

    /// Mondays have a class in another building to leave for, so the advice has something to say.
    func testMondayHasTwoClassesInDifferentBuildings() throws {
        let data = try XCTUnwrap(DemoFixtures.files.read("get/api/schedule/me/week.json"))
        let week = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let monday = try XCTUnwrap((week["days"] as? [String: Any])?["MONDAY"] as? [[String: Any]])
        XCTAssertEqual(Set(monday.compactMap { $0["buildingCode"] as? String }).count, 2)
        XCTAssertEqual(week["weekStart"] as? String, "2026-09-21")
    }
}
