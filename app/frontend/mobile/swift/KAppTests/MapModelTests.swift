import XCTest
@testable import KApp

@MainActor
final class MapModelTests: XCTestCase {

    private final class Map: MapService {
        var buildingsAnswer: Result<[Building], APIError>
        var floors: [String: Result<Conditional<FloorPlan>, APIError>]
        private(set) var asked: [String] = []

        init(_ buildings: Result<[Building], APIError>, floors: [String: Result<Conditional<FloorPlan>, APIError>] = [:]) {
            buildingsAnswer = buildings
            self.floors = floors
        }

        func buildings() async throws -> [Building] { try buildingsAnswer.get() }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
            asked.append("\(building)/\(floor)")
            return try (floors["\(building)/\(floor)"] ?? .failure(.notFound)).get()
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
    }

    private func plan(_ code: String, spaces: [FloorSpace] = []) -> FloorPlan {
        FloorPlan(code: code, level: 1, name: code, width: 100, height: 100, spaces: spaces)
    }

    private func building(_ code: String, floors: [BuildingFloor]) -> Building {
        Building(code: code, name: code, campus: "C", floors: floors)
    }

    func testItOpensOnTheFirstBuildingThatHasFloorsAtItsStartFloor() async {
        let empty = building("A", floors: [])
        let b = building("B", floors: [BuildingFloor(code: "S1", name: "S1", level: -1), BuildingFloor(code: "P1", name: "P1", level: 1)])
        let map = Map(.success([empty, b]), floors: ["B/P1": .success(.fresh(plan("P1"), etag: nil))])
        let model = MapModel(service: map)
        await model.load()
        XCTAssertEqual(model.buildingCode, "B")
        XCTAssertEqual(model.floorCode, "P1")
        guard case .loaded(let reading) = model.floor else { return XCTFail("\(model.floor)") }
        XCTAssertEqual(reading.plan.code, "P1")
    }

    func testBuildingsThatCouldNotBeReadAreFailedNotEmpty() async {
        let model = MapModel(service: Map(.failure(.offline)))
        await model.load()
        XCTAssertEqual(model.buildings, .failed(.offline))
        XCTAssertNil(model.building)
    }

    func testABuildingWithNoFloorsReadsNoFloor() async {
        let model = MapModel(service: Map(.success([building("A", floors: [])])))
        await model.load()
        XCTAssertEqual(model.buildingCode, "A")
        XCTAssertEqual(model.floor, .none)
        XCTAssertTrue(model.floors.isEmpty)
    }

    func testAFloorTheServerHasNotIsNotAConnectionFailure() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1)])
        let model = MapModel(service: Map(.success([b]), floors: ["A/P1": .failure(.notFound)]))
        await model.load()
        XCTAssertEqual(model.floor, .notFound)
    }

    func testAFloorWithNoConnectionFailsAndRetryReadsItAgain() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1)])
        let map = Map(.success([b]), floors: ["A/P1": .failure(.offline)])
        let model = MapModel(service: map)
        await model.load()
        XCTAssertEqual(model.floor, .failed(.offline))
        map.floors["A/P1"] = .success(.fresh(plan("P1"), etag: "1"))
        await model.retryFloor()
        guard case .loaded = model.floor else { return XCTFail("\(model.floor)") }
    }

    func testAFloorWithNoSpacesIsLoadedAndSaysSo() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1)])
        let model = MapModel(service: Map(.success([b]), floors: ["A/P1": .success(.fresh(plan("P1"), etag: nil))]))
        await model.load()
        guard case .loaded(let reading) = model.floor else { return XCTFail("\(model.floor)") }
        XCTAssertTrue(reading.plan.spaces.isEmpty)
    }

    func testChoosingAFloorClearsTheSelectedSpace() async {
        let space = FloorSpace(code: "x", name: "X", typeCode: "T", shape: MapFixtures.square(0, 0, 10))
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1), BuildingFloor(code: "P2", name: "P2", level: 2)])
        let model = MapModel(service: Map(.success([b]), floors: [
            "A/P1": .success(.fresh(plan("P1", spaces: [space]), etag: nil)), "A/P2": .success(.fresh(plan("P2"), etag: nil)),
        ]))
        await model.load()
        model.select(space)
        XCTAssertEqual(model.space?.code, "x")
        await model.choose(floor: "P2")
        XCTAssertNil(model.space)
        XCTAssertEqual(model.floorCode, "P2")
    }

    func testReloadingKeepsTheBuildingAndFloorTheReaderHad() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1), BuildingFloor(code: "P2", name: "P2", level: 2)])
        let map = Map(.success([b]), floors: ["A/P1": .success(.fresh(plan("P1"), etag: nil)), "A/P2": .success(.fresh(plan("P2"), etag: nil))])
        let model = MapModel(service: map)
        await model.load()
        await model.choose(floor: "P2")
        await model.reload()
        XCTAssertEqual(model.floorCode, "P2")
    }

    func testTheModeFollowsAccessibilityUnlessTheReaderChoseOrNothingIsDrawn() {
        XCTAssertEqual(MapMode.effective(preferred: nil, accessibilitySize: false, voiceOver: false, drawn: true), .canvas)
        XCTAssertEqual(MapMode.effective(preferred: nil, accessibilitySize: true, voiceOver: false, drawn: true), .list)
        XCTAssertEqual(MapMode.effective(preferred: nil, accessibilitySize: false, voiceOver: true, drawn: true), .list)
        XCTAssertEqual(MapMode.effective(preferred: .canvas, accessibilitySize: true, voiceOver: true, drawn: true), .canvas)
        XCTAssertEqual(MapMode.effective(preferred: .canvas, accessibilitySize: false, voiceOver: false, drawn: false), .list)
    }

    func testBuildingsThatFailToUpdateStayAndSayTheyWereNotUpdated() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1)])
        let map = Map(.success([b]), floors: ["A/P1": .success(.fresh(plan("P1"), etag: nil))])
        let model = MapModel(service: map)
        await model.load()
        map.buildingsAnswer = .failure(.offline)
        await model.reload()
        XCTAssertEqual(model.buildings, .loaded([b]), "what was read is not thrown away")
        XCTAssertTrue(model.buildingsStale)
        map.buildingsAnswer = .success([b])
        await model.reload()
        XCTAssertFalse(model.buildingsStale)
    }

    func testASavedFloorIsReadAgainWhenTheTabComesBackAndTheDrawingStaysIfItFails() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1)])
        let map = Map(.success([b]), floors: ["A/P1": .success(.fresh(plan("P1"), etag: "1"))])
        let model = MapModel(service: map)
        await model.appeared()
        map.floors["A/P1"] = .failure(.offline)
        await model.appeared()
        guard case .loaded(let saved) = model.floor else { return XCTFail("\(model.floor)") }
        XCTAssertNotNil(saved.savedAt, "the saved copy, with its date")
        map.floors["A/P1"] = .failure(.server(status: 500))
        await model.refresh()
        guard case .loaded(let still) = model.floor else { return XCTFail("a failed read keeps the drawing: \(model.floor)") }
        XCTAssertEqual(still.plan.code, "P1")
        map.floors["A/P1"] = .success(.fresh(plan("P1"), etag: "1"))
        await model.refresh()
        guard case .loaded(let fresh) = model.floor else { return XCTFail("\(model.floor)") }
        XCTAssertNil(fresh.savedAt)
        XCTAssertFalse(model.refreshing)
    }

    func testAFloorThatDisappearsWhileRefreshingSaysSo() async {
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1)])
        let map = Map(.success([b]), floors: ["A/P1": .success(.fresh(plan("P1"), etag: "1"))])
        let model = MapModel(service: map)
        await model.load()
        map.floors["A/P1"] = .failure(.notFound)
        await model.refresh()
        XCTAssertEqual(model.floor, .notFound)
    }

    private func result(_ code: String, floor: String = "P2", placed: Bool = true) -> SearchResult {
        SearchResult(
            code: code, buildingCode: "A", floorCode: floor, name: "N", doorCode: nil, typeCode: "T", typeName: nil,
            buildingName: "A", floorName: floor, placed: placed
        )
    }

    private func twoFloors() -> (Map, Building) {
        let drawn = FloorSpace(code: "x", name: "X", typeCode: "T", shape: MapFixtures.square(0, 0, 10))
        let undrawn = FloorSpace(code: "u", name: "U", typeCode: "T")
        let b = building("A", floors: [BuildingFloor(code: "P1", name: "P1", level: 1), BuildingFloor(code: "P2", name: "P2", level: 2)])
        return (Map(.success([b]), floors: [
            "A/P1": .success(.fresh(plan("P1"), etag: nil)), "A/P2": .success(.fresh(plan("P2", spaces: [drawn, undrawn]), etag: nil)),
        ]), b)
    }

    func testOpeningADrawnResultGoesToItsFloorSelectsItAndCentresOnIt() async {
        let model = MapModel(service: twoFloors().0)
        await model.load()
        await model.open(result("x"))
        XCTAssertEqual(model.floorCode, "P2")
        XCTAssertEqual(model.selected, "x")
        XCTAssertEqual(model.focus, "x")
        XCTAssertNil(model.preferredMode)
    }

    func testOpeningASpaceThatIsNotDrawnOpensTheListAndSelectsIt() async {
        let model = MapModel(service: twoFloors().0)
        await model.load()
        await model.open(result("u", placed: false))
        XCTAssertEqual(model.selected, "u")
        XCTAssertNil(model.focus)
        XCTAssertEqual(model.preferredMode, .list)
    }

    func testOpeningASpaceTheFloorNoLongerListsSelectsNothing() async {
        let model = MapModel(service: twoFloors().0)
        await model.load()
        await model.open(result("gone"))
        XCTAssertEqual(model.floorCode, "P2")
        XCTAssertNil(model.selected)
    }
}
