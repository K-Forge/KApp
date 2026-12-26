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
        let claim = await backend.answer(DemoFixtures.request("POST", "api/lost-and-found/items/x/claims"))
        XCTAssertEqual(claim.status, 404)
    }
}
