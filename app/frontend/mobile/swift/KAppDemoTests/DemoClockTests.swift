import XCTest
@testable import KAppDemo

final class DemoClockTests: XCTestCase {

    private let bogota = TimeZone(identifier: "America/Bogota")!

    private var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = bogota
        return calendar
    }

    override func tearDown() {
        AppClock.offset = 0
    }

    func testTheDemoOpensOnMondayThe21stOfSeptember2026At1746() {
        let parts = gregorian.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: DemoClock.start(in: bogota))
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.weekday], [2026, 9, 21, 17, 46, 2])
    }

    /// 17:46 is the phone's own, wherever the phone is.
    func testTheTimeIsThePhonesOwn() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        XCTAssertEqual(DemoClock.start(in: bogota).timeIntervalSince(DemoClock.start(in: tokyo)), 14 * 3600)
    }

    /// A phone set to another calendar reads "2026" as another year, which is why the demo never asks `Calendar.current`.
    func testItIsTheSameMomentWhateverCalendarThePhoneUses() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = bogota
        let year = buddhist.component(.year, from: DemoClock.start(in: bogota))
        XCTAssertEqual(year, 2026 + 543)
        XCTAssertEqual(gregorian.component(.year, from: DemoClock.start(in: bogota)), 2026)
    }

    func testTheAppsTimeStartsThereWhateverTheDeviceSays() {
        let phone = Date(timeIntervalSince1970: 1_800_000_000)  // another day altogether
        DemoClock.install(at: phone, in: bogota)
        XCTAssertEqual(AppClock.at(phone), DemoClock.start(in: bogota))
    }

    func testItMovesLikeAClockFromThere() {
        let phone = Date()
        DemoClock.install(at: phone, in: bogota)
        XCTAssertEqual(AppClock.at(phone.addingTimeInterval(600)), DemoClock.start(in: bogota).addingTimeInterval(600))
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
