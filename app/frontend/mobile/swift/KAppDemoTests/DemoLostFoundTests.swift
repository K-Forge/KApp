import XCTest
@testable import KAppDemo

/// The demo's list answers the filters and the cursor, so "Llaves" is not the whole list. The same cases as
/// Android's `DemoLostFoundTest`.
final class DemoLostFoundTests: XCTestCase {

    private let first = DemoFixtures.files.read("get/api/lost-and-found/items.json")!
    private let last = DemoFixtures.files.read("get/api/lost-and-found/items.next.json")!

    private func page(category: String? = nil, building: String? = nil, cursor: String? = nil) throws -> (codes: [String], next: String?) {
        let data = DemoLostFound.items(firstPage: first, lastPage: last, categoryCode: category, buildingCode: building, cursor: cursor)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let items = try XCTUnwrap(json["items"] as? [[String: Any]])
        return (items.compactMap { $0["categoryCode"] as? String }, json["nextCursor"] as? String)
    }

    func testTheListIsTheTwoExamplePagesCutInPagesOfTwo() throws {
        let one = try page()
        XCTAssertEqual(one.codes, ["KEYS", "BOTTLE"])
        let two = try page(cursor: one.next)
        XCTAssertEqual(two.codes, ["ELECTRONICS"])
        XCTAssertNil(two.next)
    }

    func testACategoryShowsOnlyItsObjects() throws {
        let keys = try page(category: "KEYS")
        XCTAssertEqual(keys.codes, ["KEYS"])
        XCTAssertNil(keys.next)
    }

    func testABuildingShowsOnlyWhatWasFoundThere() throws {
        XCTAssertEqual(try page(building: "CPC1").codes, ["BOTTLE"])
        XCTAssertEqual(try page(building: "BI").codes, ["ELECTRONICS"])
    }

    func testBothFiltersTogetherCanLeaveNothingWhichIsANormalEmptyPage() throws {
        let none = try page(category: "KEYS", building: "CPC1")
        XCTAssertEqual(none.codes, [])
        XCTAssertNil(none.next)
    }

    func testACursorThatMeansNothingStartsAtTheBeginning() throws {
        XCTAssertEqual(try page(cursor: "garbage").codes, ["KEYS", "BOTTLE"])
    }

    func testTheBackendAnswersWhatTheAppAsks() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        let categories = await backend.answer(DemoFixtures.request("GET", "api/lost-and-found/categories"))
        XCTAssertEqual(categories.status, 200)
        // What the app's own models read, not just JSON.
        XCTAssertFalse(try JSONDecoder().decode(LostCategoryList.self, from: categories.body).items.isEmpty)
        let items = await backend.answer(DemoFixtures.request("GET", "api/lost-and-found/items", query: ["limit": "20", "categoryCode": "KEYS"]))
        XCTAssertEqual(items.status, 200)
        XCTAssertEqual(try JSONDecoder().decode(PublicItemPage.self, from: items.body).items.count, 1)
        let claims = await backend.answer(DemoFixtures.request("GET", "api/lost-and-found/me/claims"))
        XCTAssertEqual(claims.status, 200)
        // Claiming is answered by the desk, with the service's rules: no description is a 400, an unlisted object a 404.
        let claim = await backend.answer(DemoFixtures.request("POST", "api/lost-and-found/items/x/claims"))
        XCTAssertEqual(claim.status, 400)
    }
}

/// The examples are from December and the demo lives in September: nothing may be dated after the demo's clock.
final class DemoDatesTests: XCTestCase {

    private let names = ["items", "items.next", "me/claims", "me/handed-in"]
    private var examples: [Data] { names.compactMap { DemoFixtures.files.read("get/api/lost-and-found/\($0).json") } }

    private func texts(in json: Any) -> [String] {
        switch json {
        case let object as [String: Any]: return object.values.flatMap(texts(in:))
        case let array as [Any]: return array.flatMap(texts(in:))
        case let text as String: return [text]
        default: return []
        }
    }

    func testNoDateIsAfterTheDemosClockAndTheNewestIsWithinADay() throws {
        let now = DemoClock.start(in: TimeZone(identifier: "UTC")!)
        let days = DemoDates.days(newestIn: examples, now: now)
        XCTAssertEqual(examples.count, 4)
        var newest = Date.distantPast
        for example in examples {
            let moved = DemoDates.shifted(example, byDays: days)
            for text in texts(in: try JSONSerialization.jsonObject(with: moved)) where text.hasPrefix("20") && (text.count == 10 || text.count == 20) {
                let date = try XCTUnwrap(text.count == 20 ? ISO8601DateFormatter().date(from: text) : ISO8601DateFormatter().date(from: text + "T00:00:00Z"))
                XCTAssertLessThanOrEqual(date, now, text)
                newest = max(newest, date)
            }
        }
        XCTAssertGreaterThan(newest, now.addingTimeInterval(-86_400))
    }

    func testEveryDateMovesTheSameSoTheirDistancesStay() throws {
        let data = try XCTUnwrap(DemoFixtures.files.read("get/api/lost-and-found/items.json"))
        let moved = DemoDates.shifted(data, byDays: -95)
        let before = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["items"] as? [[String: Any]])
        let after = try XCTUnwrap((JSONSerialization.jsonObject(with: moved) as? [String: Any])?["items"] as? [[String: Any]])
        XCTAssertEqual(before.count, after.count)
        XCTAssertNotEqual(before.first?["foundOn"] as? String, after.first?["foundOn"] as? String)
        XCTAssertEqual(before.first?["categoryCode"] as? String, after.first?["categoryCode"] as? String)
        func day(_ item: [String: Any]) -> Date { ISO8601DateFormatter().date(from: (item["foundOn"] as! String) + "T00:00:00Z")! }
        XCTAssertEqual(day(before[0]).timeIntervalSince(day(before[1])), day(after[0]).timeIntervalSince(day(after[1])), accuracy: 1)
    }

    func testNothingMovesWhenThereIsNothingToMove() {
        let data = Data(#"{"items":[]}"#.utf8)
        XCTAssertEqual(DemoDates.shifted(data, byDays: 0), data)
        XCTAssertEqual(DemoDates.days(newestIn: [data], now: Date()), 0)
    }
}
