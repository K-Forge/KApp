import XCTest
@testable import KApp

@MainActor
final class MapModelTests: XCTestCase {

    private final class Map: MapService {
        var buildingsAnswer: Result<[Building], APIError>
        var floors: [String: Result<Conditional<FloorPlan>, APIError>]
        var delays: [String: Duration] = [:]
        var buildingsDelay: Duration?
        private(set) var buildingsCalls = 0
        private(set) var asked: [String] = []

        init(_ buildings: Result<[Building], APIError>, floors: [String: Result<Conditional<FloorPlan>, APIError>] = [:]) {
            buildingsAnswer = buildings
            self.floors = floors
        }

        func buildings() async throws -> [Building] {
            buildingsCalls += 1
            if let wait = buildingsDelay { try await Task.sleep(for: wait) }
            return try buildingsAnswer.get()
        }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
            asked.append("\(building)/\(floor)")
            if let wait = delays["\(building)/\(floor)"] { try await Task.sleep(for: wait) }
            return try (floors["\(building)/\(floor)"] ?? .failure(.notFound)).get()
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        private(set) var directionsAsked = 0
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions {
            directionsAsked += 1
            throw APIError.notFound
        }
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

    private func result(_ code: String, building: String = "A", floor: String = "P2", placed: Bool = true) -> SearchResult {
        SearchResult(
            code: code, buildingCode: building, floorCode: floor, name: "N", doorCode: nil, typeCode: "T", typeName: nil,
            buildingName: building, floorName: floor, placed: placed
        )
    }

    /// The same space code `x` in two buildings, as the contract allows: codes are unique only inside a building.
    private func twoBuildings(extra: [String: Result<Conditional<FloorPlan>, APIError>] = [:]) -> Map {
        let drawn = FloorSpace(code: "x", name: "X", typeCode: "T", shape: MapFixtures.square(0, 0, 10))
        let undrawn = FloorSpace(code: "u", name: "U", typeCode: "T")
        func floors(_ code: String) -> [BuildingFloor] { [BuildingFloor(code: "P1", name: "P1", level: 1), BuildingFloor(code: "P2", name: "P2", level: 2)] }
        var answers: [String: Result<Conditional<FloorPlan>, APIError>] = [
            "A/P1": .success(.fresh(plan("P1", spaces: [drawn]), etag: nil)),
            "A/P2": .success(.fresh(plan("P2", spaces: [drawn, undrawn]), etag: nil)),
            "B/P1": .success(.fresh(plan("P1", spaces: [drawn]), etag: nil)),
            "B/P2": .success(.fresh(plan("P2", spaces: [drawn]), etag: nil)),
        ]
        answers.merge(extra) { _, new in new }
        return Map(.success([building("A", floors: floors("A")), building("B", floors: floors("B"))]), floors: answers)
    }

    func testOpeningADrawnResultGoesToItsFloorSelectsItAndCentresOnIt() async {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("x", building: "B", floor: "P2"))
        XCTAssertEqual(model.buildingCode, "B")
        XCTAssertEqual(model.floorCode, "P2")
        XCTAssertEqual(model.selected, "x")
        XCTAssertEqual(model.focus, "x")
        XCTAssertNil(model.chosenMode)
        XCTAssertNil(model.openNotice)
    }

    func testTheStepsOfASpaceSurviveTheFloorBeingReadAgain() async throws {
        let map = twoBuildings()
        let model = MapModel(service: map)
        await model.load()
        await model.open(result("x", building: "B", floor: "P2"))
        let space = try XCTUnwrap(model.space)
        let first = try XCTUnwrap(model.directions(for: space))
        first.show()
        try await Task.sleep(for: .milliseconds(100))
        await model.refresh()
        let again = try XCTUnwrap(model.directions(for: try XCTUnwrap(model.space)))
        XCTAssertTrue(first === again, "the same model, not a new one asking again")
        XCTAssertTrue(again.isOpen)
        XCTAssertEqual(map.directionsAsked, 1)
    }

    func testAnotherSpaceGetsItsOwnStepsAndStartsFolded() async throws {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("x", building: "B", floor: "P2"))
        let first = try XCTUnwrap(model.directions(for: try XCTUnwrap(model.space)))
        first.show()
        let other = FloorSpace(code: "y", name: "y", typeCode: "OTHER", shape: [])
        XCTAssertFalse(first === model.directions(for: other))
        XCTAssertFalse(try XCTUnwrap(model.directions(for: other)).isOpen)
    }

    func testFromAClassTheCardOpensWithTheStepsAskedAndFromASearchItDoesNot() async throws {
        let map = twoBuildings()
        let model = MapModel(service: map)
        await model.load()
        await model.open(result("x", building: "B", floor: "P2").target, withDirections: true)
        let model1 = try XCTUnwrap(model.directions(for: try XCTUnwrap(model.space)))
        XCTAssertTrue(model1.isOpen)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(map.directionsAsked, 1)

        let search = MapModel(service: twoBuildings())
        await search.load()
        await search.open(result("x", building: "B", floor: "P2"))
        XCTAssertFalse(try XCTUnwrap(search.directions(for: try XCTUnwrap(search.space))).isOpen)
        XCTAssertFalse(search.directionsOpen)
    }

    func testTapCloseThenFromAClassOpensUnfoldedAndAsksOnce() async throws {
        let map = twoBuildings()
        let model = MapModel(service: map)
        await model.load()
        let target = result("x", building: "B", floor: "P2").target
        await model.open(target)
        let tapped = try XCTUnwrap(model.directions(for: try XCTUnwrap(model.space)))
        XCTAssertFalse(tapped.isOpen)
        model.select(nil)
        await model.open(target, withDirections: true)
        let fromClass = try XCTUnwrap(model.directions(for: try XCTUnwrap(model.space)))
        XCTAssertTrue(fromClass.isOpen)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(map.directionsAsked, 1)
    }

    func testFromAClassCloseThenTapOpensFolded() async throws {
        let model = MapModel(service: twoBuildings())
        await model.load()
        let target = result("x", building: "B", floor: "P2").target
        await model.open(target, withDirections: true)
        let space = try XCTUnwrap(model.space)
        XCTAssertTrue(try XCTUnwrap(model.directions(for: space)).isOpen)
        model.select(nil)
        model.select(space)
        XCTAssertFalse(try XCTUnwrap(model.directions(for: space)).isOpen)
    }

    func testTappingAnotherSpaceFoldsTheSectionOpenedFromAClass() async throws {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("x", building: "B", floor: "P2").target, withDirections: true)
        XCTAssertTrue(model.directionsOpen)
        model.select(FloorSpace(code: "y", name: "y", typeCode: "OTHER", shape: []))
        XCTAssertFalse(model.directionsOpen)
    }

    func testABuildingTheListDoesNotHaveSelectsNothingAndSaysSo() async {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("x", building: "Z", floor: "P1"))
        XCTAssertEqual(model.buildingCode, "A", "nothing moved")
        XCTAssertNil(model.selected, "not the x of another building")
        XCTAssertEqual(model.openNotice, MapModel.gone)
    }

    func testAFloorTheBuildingDoesNotHaveDoesNotFallBackToTheStartFloor() async {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("x", building: "B", floor: "P9"))
        XCTAssertNil(model.selected)
        XCTAssertEqual(model.openNotice, MapModel.gone)
        XCTAssertNotEqual(model.floorCode, "P9")
    }

    func testASpaceTheFloorDoesNotListSaysSoEvenIfAnotherFloorHasThatCode() async {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("u", building: "B", floor: "P2"))
        XCTAssertNil(model.selected)
        XCTAssertEqual(model.openNotice, MapModel.gone)
    }

    func testChangingFloorWhileAResultOpensLeavesTheReadersFloorUntouched() async {
        let map = twoBuildings()
        map.delays["A/P2"] = .milliseconds(150)
        let model = MapModel(service: map)
        await model.load()
        let opening = Task { await model.open(result("x", building: "A", floor: "P2")) }
        try? await Task.sleep(for: .milliseconds(30))
        await model.choose(floor: "P1")
        await opening.value
        XCTAssertEqual(model.floorCode, "P1")
        XCTAssertNil(model.selected, "the x of the floor the reader left is not selected on theirs")
    }

    func testRetryingAFloorThatFailedSelectsTheSpaceSearchedFor() async {
        let map = twoBuildings(extra: ["B/P2": .failure(.offline)])
        let model = MapModel(service: map)
        await model.load()
        await model.open(result("x", building: "B", floor: "P2"))
        XCTAssertEqual(model.floor, .failed(.offline))
        map.floors["B/P2"] = map.floors["B/P1"]
        await model.retryFloor()
        XCTAssertEqual(model.selected, "x")
    }

    func testASpaceThatIsNotDrawnOpensTheListOnlyForThatOpening() async {
        let model = MapModel(service: twoBuildings())
        await model.load()
        await model.open(result("u", building: "A", floor: "P2", placed: false))
        XCTAssertEqual(model.selected, "u")
        XCTAssertNil(model.focus)
        XCTAssertEqual(model.chosenMode, .list)
        XCTAssertNil(model.preferredMode, "what the reader chose is not overwritten")
        await model.choose(floor: "P1")
        XCTAssertNil(model.chosenMode, "the next floor opens as the reader had it")
        model.setMode(.canvas)
        XCTAssertEqual(model.chosenMode, .canvas)
    }

    func testAClassRoomOpensWhereTheMapSaysItIsThroughTheSameOpen() async {
        let room = FloorSpace(code: "612", name: "Aula 612", typeCode: "T", shape: MapFixtures.square(0, 0, 10))
        let other = FloorSpace(code: "612", name: "Otra 612", typeCode: "T", shape: MapFixtures.square(0, 0, 10))
        let ec = building("EC", floors: [BuildingFloor(code: "P1", name: "P1", level: 1), BuildingFloor(code: "P6", name: "Piso 6", level: 6)])
        let mu = building("MU", floors: [BuildingFloor(code: "P1", name: "P1", level: 1), BuildingFloor(code: "P6", name: "P6", level: 6)])
        let map = Map(.success([ec, mu]), floors: [
            "EC/P1": .success(.fresh(plan("P1"), etag: nil)), "EC/P6": .success(.fresh(plan("P6", spaces: [room]), etag: nil)),
            "MU/P1": .success(.fresh(plan("P1"), etag: nil)), "MU/P6": .success(.fresh(plan("P6", spaces: [other]), etag: nil)),
        ])
        let model = MapModel(service: map)
        await model.load()
        let detail = ScheduleFixtures.space(building: "EC")
        XCTAssertEqual(detail.target, SpaceTarget(buildingCode: "EC", floorCode: "P6", code: "612"))
        await model.open(detail.target)
        XCTAssertEqual(model.buildingCode, "EC")
        XCTAssertEqual(model.floorCode, "P6")
        XCTAssertEqual(model.space?.name, "Aula 612", "not the 612 of another building")
        XCTAssertEqual(model.focus, "612")
    }

    // MARK: Opening before the buildings were ever read

    private let wantedX = SpaceTarget(buildingCode: "B", floorCode: "P2", code: "x")

    func testTheTabAppearingAndAnOpenAtTheSameTimeReadTheBuildingsOnceAndLandOnTheRoom() async {
        for opensFirst in [true, false] {
            let map = twoBuildings()
            map.buildingsDelay = .milliseconds(80)
            let model = MapModel(service: map)
            if opensFirst {
                async let opening: Void = model.open(wantedX)
                try? await Task.sleep(for: .milliseconds(10))
                async let appearing: Void = model.appeared()
                _ = await (opening, appearing)
            } else {
                async let appearing: Void = model.appeared()
                try? await Task.sleep(for: .milliseconds(10))
                async let opening: Void = model.open(wantedX)
                _ = await (appearing, opening)
            }
            XCTAssertEqual(map.buildingsCalls, 1, "one reading, shared (opens first: \(opensFirst))")
            XCTAssertEqual(model.buildingCode, "B")
            XCTAssertEqual(model.floorCode, "P2")
            XCTAssertEqual(model.selected, "x", "the room is selected (opens first: \(opensFirst))")
            XCTAssertEqual(map.asked, ["B/P2"], "straight to its floor, never the start floor first")
        }
    }

    func testBuildingsThatCannotBeReadAreAFailureNotAPlaceThatIsGoneAndRetryOpensTheRoom() async {
        let map = twoBuildings()
        let good = map.buildingsAnswer
        map.buildingsAnswer = .failure(.offline)
        let model = MapModel(service: map)
        await model.open(wantedX)
        XCTAssertEqual(model.buildings, .failed(.offline))
        XCTAssertNil(model.openNotice, "the map did not answer: that is not \"gone\"")
        map.buildingsAnswer = good
        await model.reload()
        XCTAssertEqual(model.buildingCode, "B")
        XCTAssertEqual(model.selected, "x")
    }

    func testWhatTheReaderChoosesBeforeRetryingDropsTheWaitingDestination() async {
        let map = twoBuildings()
        let good = map.buildingsAnswer
        map.buildingsAnswer = .failure(.offline)
        let model = MapModel(service: map)
        await model.open(wantedX)
        await model.choose(building: "A")
        map.buildingsAnswer = good
        await model.reload()
        XCTAssertNil(model.selected)
        XCTAssertEqual(model.buildingCode, "A", "the start of the first building with floors, not the dropped destination")
    }
}
