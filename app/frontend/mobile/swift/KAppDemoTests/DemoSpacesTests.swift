import XCTest
@testable import KAppDemo

/// The demo has no network, so its search answers from the floors it carries: real spaces, found by whole
/// words as the API documents, and every one of them opens. The same cases as Android's `DemoSpacesTest`.
final class DemoSpacesTests: XCTestCase {

    private let demo = DemoSpaces(files: DemoFixtures.files)

    private struct Page {
        let content: [[String: Any]]
        let totalElements: Int
        let last: Bool

        func codes() -> [String] { content.compactMap { $0["code"] as? String } }
        func types() -> [String?] { content.map { $0["typeCode"] as? String } }
        func placed() -> [Bool] { content.map { Self.isPlaced($0) } }

        /// A space is on the plan when it has a shape to draw: three corners at least.
        static func isPlaced(_ space: [String: Any]) -> Bool { (space["shape"] as? [Any] ?? []).count >= 3 }
    }

    private func search(_ query: String?, type: String? = nil, page: Int = 0, size: Int = 20) throws -> Page {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: demo.search(query: query, type: type, page: page, size: size)) as? [String: Any])
        return Page(
            content: json["content"] as? [[String: Any]] ?? [],
            totalElements: json["totalElements"] as? Int ?? -1,
            last: json["last"] as? Bool ?? false
        )
    }

    func testADoorNumberFindsItsRoomAndItsOwnCodeComesFirst() throws {
        let found = try search("405")
        XCTAssertFalse(found.content.isEmpty)
        XCTAssertEqual(found.content[0]["doorCode"] as? String, "405")
        XCTAssertEqual(found.content[0]["buildingCode"] as? String, "EC")
    }

    func testItIgnoresCaseAndAccents() throws {
        XCTAssertTrue(try search("CAFETERIA").types().contains("CAFETERIA"))
        XCTAssertEqual(try search("cafetería").totalElements, try search("CAFETERIA").totalElements)
    }

    func testItMatchesWholeWordsNotPrefixes() throws {
        XCTAssertGreaterThan(try search("cafeteria").totalElements, 0)
        XCTAssertEqual(try search("cafet").totalElements, 0)
    }

    func testEveryWordOfTheQueryHasToBeThere() throws {
        XCTAssertEqual(try search("cafeteria biblioteca").totalElements, 0)
        XCTAssertTrue(try search("aula 405").content.allSatisfy { ($0["name"] as? String)?.contains("405") == true })
    }

    func testATypeListsEverySpaceOfItAndNothingElse() throws {
        let restrooms = try search(nil, type: "RESTROOM", size: 100)
        XCTAssertGreaterThan(restrooms.totalElements, 0)
        XCTAssertTrue(restrooms.types().allSatisfy { $0 == "RESTROOM" })
    }

    func testPagesGoFromTheFirstToTheLastWithoutRepeatingASpace() throws {
        let first = try search(nil, size: 20)
        let second = try search(nil, page: 1, size: 20)
        XCTAssertEqual(first.content.count, 20)
        XCTAssertGreaterThan(first.totalElements, 40)
        XCTAssertFalse(first.last)
        func keys(_ page: Page) -> Set<String> {
            Set(page.content.map { "\($0["buildingCode"] ?? "")/\($0["code"] ?? "")" })
        }
        XCTAssertTrue(keys(first).isDisjoint(with: keys(second)))
        let lastPage = (first.totalElements - 1) / 20
        XCTAssertTrue(try search(nil, page: lastPage).last)
        XCTAssertTrue(try search(nil, page: lastPage + 1).content.isEmpty)
    }

    func testSomeOfWhatItFindsIsNotOnThePlanAndSaysSoByHavingNoShape() throws {
        let classrooms = try search(nil, type: "CLASSROOM", size: 100)
        XCTAssertTrue(classrooms.placed().contains(false))
        XCTAssertTrue(try search(nil, type: "CAFETERIA").placed().contains(true))
    }

    func testTheCatalogueHasTheTypesTheFloorsUseByTheirNames() throws {
        let types = try XCTUnwrap(JSONSerialization.jsonObject(with: demo.types()) as? [[String: String]])
        XCTAssertEqual(types.first { $0["code"] == "RESTROOM" }?["name"], "Baño")
        XCTAssertEqual(Set(types.compactMap { $0["code"] }).count, types.count)
        XCTAssertTrue(types.contains { $0["code"] == "LIBRARY" })
    }

    func testEverySpaceItCanFindOpensOnItsOwnFloorAndBuilding() throws {
        for hit in try search(nil, size: 100).content {
            let building = try XCTUnwrap(hit["buildingCode"] as? String)
            let code = try XCTUnwrap(hit["code"] as? String)
            let data = try XCTUnwrap(demo.detail(buildingCode: building, code: code), "\(building) \(code) does not open")
            let detail = try JSONDecoder().decode(SpaceDetail.self, from: data)
            XCTAssertEqual(detail.building.code, building)
            XCTAssertEqual(detail.floor.code, hit["floorCode"] as? String)
            let opened = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(Page.isPlaced(opened), Page.isPlaced(hit))
        }
    }

    func testARoomThatDoesNotExistDoesNotOpen() {
        XCTAssertNil(demo.detail(buildingCode: "EC", code: "NO-SUCH-ROOM"))
        XCTAssertNil(demo.detail(buildingCode: "ZZ", code: "405"))
    }

    func testAnEmptyAnswerIsStillAnAnswer() throws {
        let none = try search("zzzzzz")
        XCTAssertEqual(none.totalElements, 0)
        XCTAssertTrue(none.last)
    }

    func testTheBackendAnswersTheSearchTheTypesAndARoomWithNoFile() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        let found = await backend.answer(DemoFixtures.request("GET", "api/map/spaces/search", query: ["q": "cafeteria"]))
        XCTAssertEqual(found.status, 200)
        let types = await backend.answer(DemoFixtures.request("GET", "api/map/space-types"))
        XCTAssertEqual(types.status, 200)
        let hit = try XCTUnwrap(search(nil, type: "CLASSROOM", size: 100).content.first)
        let room = await backend.answer(DemoFixtures.request(
            "GET", "api/map/spaces/\(hit["code"] as? String ?? "")", query: ["buildingCode": hit["buildingCode"] as? String ?? ""]
        ))
        XCTAssertEqual(room.status, 200)
        let missing = await backend.answer(DemoFixtures.request("GET", "api/map/spaces/NO-SUCH-ROOM", query: ["buildingCode": "EC"]))
        XCTAssertEqual(missing.status, 404)
    }
}
