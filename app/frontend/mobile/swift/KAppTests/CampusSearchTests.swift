import XCTest
@testable import KApp

@MainActor
final class CampusSearchTests: XCTestCase {

    private final class Search: MapService {
        var pages: [String: SpacePage] = [:]
        var failure: APIError?
        var delays: [String: Duration] = [:]
        var types: [SpaceType]? = [SpaceType("RESTROOM", "Baño", "FACILITIES")]
        private(set) var asked: [String] = []

        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage {
            let key = "\(query ?? "-")|\(type ?? "-")|\(page)"
            asked.append(key)
            if let wait = delays[query ?? ""] { try await Task.sleep(for: wait) }
            if let failure { throw failure }
            return pages[key] ?? SpacePage()
        }

        func spaceTypes() async throws -> [SpaceType] { try types ?? { throw APIError.notFound }() }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
        func buildings() async throws -> [Building] {
            [Building(code: "A", name: "Edificio A", campus: "C", floors: [BuildingFloor(code: "P1", name: "Piso 1", level: 1)])]
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    }

    private func hit(_ code: String, door: String? = nil, name: String? = nil, building: String = "A", shape: Bool = true) -> SpaceHit {
        SpaceHit(code: code, doorCode: door, name: name, buildingCode: building, floorCode: "P1", shape: shape ? MapFixtures.square(0, 0, 10) : [])
    }

    private func make(_ api: Search) -> CampusSearchModel {
        CampusSearchModel(search: CampusSearch(map: api), pause: .milliseconds(30))
    }

    func testARequestToFocusIsTakenOnce() {
        let model = make(Search())
        XCTAssertFalse(model.takeFocusRequest())
        model.askForFocus()
        XCTAssertTrue(model.takeFocusRequest(), "a field built after the request still answers it")
        XCTAssertFalse(model.takeFocusRequest(), "a later visit does not raise the keyboard again")
    }

    func testNothingTypedAsksNothing() async {
        let api = Search()
        let model = make(api)
        model.onQuery("   ")
        XCTAssertEqual(model.state, .idle)
        XCTAssertTrue(api.asked.isEmpty)
    }

    func testOneCharacterIsTooShortAndNotAsked() async {
        let api = Search()
        let model = make(api)
        model.onQuery("a")
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(model.state, .tooShort)
        XCTAssertTrue(api.asked.isEmpty)
    }

    func testTypingQuicklyAsksOnceWithTheWholeWord() async {
        let api = Search()
        api.pages["cafeteria|-|0"] = SpacePage(content: [hit("c1", name: "Cafetería")], totalElements: 1)
        let model = make(api)
        for n in 1...9 {
            model.onQuery(String("cafeteria".prefix(n)))
            try? await Task.sleep(for: .milliseconds(3))
        }
        await model.settled()
        XCTAssertEqual(api.asked, ["cafeteria|-|0"])
    }

    func testAnOlderAnswerNeverReplacesANewerOne() async {
        let api = Search()
        api.delays["lenta"] = .milliseconds(400)
        api.pages["lenta|-|0"] = SpacePage(content: [hit("old", name: "Vieja")], totalElements: 1)
        api.pages["rapida|-|0"] = SpacePage(content: [hit("new", name: "Nueva")], totalElements: 1)
        let model = make(api)
        model.onQuery("lenta")
        try? await Task.sleep(for: .milliseconds(100))
        model.onQuery("rapida")
        await model.settled()
        try? await Task.sleep(for: .milliseconds(500))
        guard case .results(let items, _, _, _, _, _) = model.state else { return XCTFail("\(model.state)") }
        XCTAssertEqual(items.map(\.code), ["new"])
    }

    func testResultsAreNamedWithTheirBuildingAndFloorNeverTheInternalCode() async {
        let api = Search()
        api.pages["302|-|0"] = SpacePage(content: [hit("x-17", door: "302", name: "Lab", building: "A"), hit("y", name: "Otro", building: "Z")], totalElements: 2)
        let model = make(api)
        model.onQuery("302")
        await model.settled()
        guard case .results(let items, _, _, _, _, _) = model.state else { return XCTFail("\(model.state)") }
        XCTAssertEqual(items[0].title, "302")
        XCTAssertEqual(items[0].buildingName, "Edificio A")
        XCTAssertEqual(items[0].floorName, "Piso 1")
        XCTAssertEqual(items[1].buildingName, "Z", "a building the list does not have says its code, never the internal one")
    }

    func testAShortcutAsksAtOnceByTypeAndClearsWhatWasTyped() async {
        let api = Search()
        api.pages["-|RESTROOM|0"] = SpacePage(content: [hit("b1", name: "Baño")], totalElements: 1)
        let model = make(api)
        model.onQuery("x")
        model.toggle("RESTROOM")
        await model.settled()
        XCTAssertEqual(model.query, "")
        XCTAssertEqual(api.asked, ["-|RESTROOM|0"])
        model.toggle("RESTROOM")
        XCTAssertEqual(model.state, .idle)
    }

    func testNoResultsIsItsOwnAnswerAndFailuresAreDifferentFromIt() async {
        let api = Search()
        let model = make(api)
        model.onQuery("nada")
        await model.settled()
        XCTAssertEqual(model.state, .empty)
        api.failure = .offline
        model.retry()
        await model.settled()
        XCTAssertEqual(model.state, .offline)
        api.failure = .server(status: 500)
        model.retry()
        await model.settled()
        XCTAssertEqual(model.state, .failed)
    }

    func testTheNextPageIsAddedOnceAndAResultInTwoPagesIsListedOnce() async {
        let api = Search()
        api.pages["sala|-|0"] = SpacePage(content: [hit("a"), hit("b")], page: 0, totalElements: 3, last: false)
        api.pages["sala|-|1"] = SpacePage(content: [hit("b"), hit("c")], page: 1, totalElements: 3, last: true)
        let model = make(api)
        model.onQuery("sala")
        await model.settled()
        model.loadMore()
        await model.settled()
        guard case .results(let items, _, let more, let page, _, _) = model.state else { return XCTFail("\(model.state)") }
        XCTAssertEqual(items.map(\.code), ["a", "b", "c"])
        XCTAssertFalse(more)
        XCTAssertEqual(page, 1)
        model.loadMore()
        XCTAssertEqual(api.asked.count, 2, "no page after the last one")
    }

    func testAPageThatDoesNotArriveKeepsWhatWasReadAndSaysSo() async {
        let api = Search()
        api.pages["sala|-|0"] = SpacePage(content: [hit("a")], totalElements: 2, last: false)
        let model = make(api)
        model.onQuery("sala")
        await model.settled()
        api.failure = .offline
        model.loadMore()
        await model.settled()
        guard case .results(let items, _, _, _, let loading, let failed) = model.state else { return XCTFail("\(model.state)") }
        XCTAssertEqual(items.map(\.code), ["a"])
        XCTAssertFalse(loading)
        XCTAssertTrue(failed)
    }

    func testTheNormalisedWordsDropRepeatedSpacesAndNeedTwoCharacters() {
        XCTAssertEqual(CampusSearch.normalise("  sala   de  sistemas "), "sala de sistemas")
        XCTAssertNil(CampusSearch.normalise(" a "))
        XCTAssertNil(CampusSearch.normalise(""))
        XCTAssertEqual(CampusSearch.normalise(String(repeating: "a", count: 150))?.count, 100, "q takes at most 100 characters")
    }

    func testHitsDecodeWithoutAShapeAndSayTheyAreNotPlaced() throws {
        let json = #"{"content":[{"code":"1","name":"X","typeCode":"T","buildingCode":"A","floorCode":"P1"}],"page":0,"totalElements":1,"last":true}"#
        let page = try JSONDecoder().decode(SpacePage.self, from: Data(json.utf8))
        XCTAssertFalse(page.content[0].placed)
        let box = #"{"content":[{"code":"1","typeCode":"T","buildingCode":"A","floorCode":"P1","bounds":{"x":0,"y":0,"width":5,"height":5}}],"page":0,"totalElements":1,"last":true}"#
        XCTAssertFalse(try JSONDecoder().decode(SpacePage.self, from: Data(box.utf8)).content[0].placed, "the plan draws from three points, so does the result")
    }

    func testShortcutsAreTypesTheStyleDrawsWithoutPlacesToPassThrough() throws {
        let style = MapStyle.bundled
        let drawn = try XCTUnwrap(style.typeIcons.keys.first)
        let types = [SpaceType(drawn, "Dibujado", "SOCIAL"), SpaceType("ELEVATOR_X", "Paso", "CIRCULATION"), SpaceType("NEW_THING", "Algo", "SOCIAL")]
        XCTAssertEqual(SearchShortcuts.of(types, style: style).map(\.typeCode), [drawn], "no circulation, and none the style does not draw")
        XCTAssertTrue(SearchShortcuts.of([], style: style).isEmpty)
        let ordered = SearchShortcuts.of(
            [SpaceType("B", "b", "TEACHING"), SpaceType("A", "a", "FACILITIES")], style: style, symbol: { _, _ in "star" }
        )
        XCTAssertEqual(ordered.map(\.typeCode), ["A", "B"], "what is needed on the way comes before where class is")
    }

    func testTheShortcutsAreReadOnceAndTheCatalogueFailingLeavesNone() async {
        let api = Search()
        api.types = nil
        let model = make(api)
        await model.loadShortcuts()
        XCTAssertTrue(model.shortcuts.isEmpty)
    }
}
