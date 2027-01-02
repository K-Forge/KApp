import XCTest
@testable import KApp

@MainActor
final class RoomNamesTests: XCTestCase {

    private func lesson(room: String?, building: String? = "MU") -> ClassOccurrence {
        ScheduleFixtures.occurrence(room: room, building: building)
    }

    private func space(_ name: String?) -> SpaceDetail {
        SpaceDetail(
            code: "P2-A", doorCode: "P2-A", name: name, typeName: nil, capacity: nil,
            effectiveAccessibility: nil, note: nil,
            floor: SpaceFloor(code: "P2", name: "Piso 2"),
            building: SpaceBuilding(code: "MU", name: "Edificio Museo", campus: nil)
        )
    }

    // MARK: the words

    func testOnlyACodeWithADashCanBeNamed() {
        XCTAssertTrue(RoomText.isRoomCode("P2-A"))
        XCTAssertFalse(RoomText.isRoomCode("405"))
    }

    func testTheMapNameCountsOnlyWhenItAddsSomething() {
        XCTAssertEqual(RoomText.mapName(room: "P2-A", name: "  Sala de música "), "Sala de música")
        XCTAssertNil(RoomText.mapName(room: "P2-A", name: nil))
        XCTAssertNil(RoomText.mapName(room: "P2-A", name: "   "))
        XCTAssertNil(RoomText.mapName(room: "P2-A", name: "p2-a"), "the code again")
        XCTAssertNil(RoomText.mapName(room: "405", name: "Aula 405"), "a door number is said as it is")
    }

    func testTheRoomBlockNeverSaysTheInternalCodeWhenTheMapHasAName() {
        XCTAssertEqual(RoomText.shown(room: "P2-SALA-COMPUTO-1", doorCode: nil, name: "Sala de cómputo 1"), "Sala de cómputo 1")
        XCTAssertEqual(RoomText.shown(room: "P2-A", doorCode: "201", name: "Sala de música"), "201")
        XCTAssertEqual(RoomText.shown(room: "405", doorCode: " ", name: "Aula 405"), "405")
        XCTAssertEqual(RoomText.shown(room: "P2-A", doorCode: nil, name: nil), "P2-A", "there is nothing else to say")
        XCTAssertNil(RoomText.shown(room: nil, doorCode: nil, name: nil))
    }

    func testTheRoomLineIsTheSameTableAsAndroid() {
        XCTAssertEqual(RoomText.text(room: nil, name: nil, place: "Sede Principal"), "Sin salón asignado")
        XCTAssertEqual(RoomText.short(room: "405", name: nil, place: "Edificio Central"), "405 · Central")
        XCTAssertEqual(RoomText.short(room: nil, name: nil, place: "Sede Principal"), "Sin salón asignado")
        XCTAssertEqual(RoomText.short(room: "405", name: nil, place: nil), "405", "the Day card: a pin instead of the word")
        XCTAssertEqual(RoomText.text(room: "405", name: nil, place: nil), "Salón 405")
        XCTAssertEqual(RoomText.text(room: "405", name: nil, place: "Edificio Central"), "Salón 405 · Edificio Central")
        XCTAssertEqual(RoomText.text(room: "P2-A", name: "Sala de música", place: nil), "Sala de música")
        XCTAssertEqual(RoomText.text(room: "P2-A", name: "Sala de música", place: "Edificio Museo"), "Sala de música · Edificio Museo")
    }

    // MARK: asking the map

    func testTheCodeIsAskedOnceAndTheNameKept() async {
        let map = StubMap()
        map.spaces["MU/P2-A"] = .success(space("Sala de música"))
        let rooms = RoomNames(map: map)
        let day = [lesson(room: "P2-A")]
        XCTAssertNil(rooms.name(for: day[0]), "before the answer the code is what is said")
        await rooms.ensure(day: day)
        await rooms.ensure(day: day)
        XCTAssertEqual(map.asked, ["MU/P2-A"])
        XCTAssertEqual(rooms.name(for: day[0]), "Sala de música")
    }

    func testDoorNumbersAndClassesWithoutRoomOrBuildingAreNeverAsked() async {
        let map = StubMap()
        let rooms = RoomNames(map: map)
        await rooms.ensure(day: [lesson(room: "405"), lesson(room: nil), lesson(room: "P2-A", building: nil)])
        XCTAssertTrue(map.asked.isEmpty)
    }

    func testARoomTheMapDoesNotKnowIsNotAskedAgain() async {
        let map = StubMap()
        let rooms = RoomNames(map: map)
        let day = [lesson(room: "P2-A")]
        await rooms.ensure(day: day)
        await rooms.ensure(day: day)
        XCTAssertEqual(map.asked, ["MU/P2-A"])
        XCTAssertNil(rooms.name(for: day[0]))
    }

    func testAMapThatDoesNotAnswerIsAskedAgainLater() async {
        let map = StubMap()
        map.spaces["MU/P2-A"] = .failure(.offline)
        let rooms = RoomNames(map: map)
        let day = [lesson(room: "P2-A")]
        await rooms.ensure(day: day)
        XCTAssertNil(rooms.name(for: day[0]))
        map.spaces["MU/P2-A"] = .success(space("Sala de música"))
        await rooms.ensure(day: day)
        XCTAssertEqual(map.asked, ["MU/P2-A", "MU/P2-A"])
        XCTAssertEqual(rooms.name(for: day[0]), "Sala de música")
    }

    func testTheScheduleSaysTheNameOnlyOnceItIsKnown() async {
        let map = StubMap()
        map.spaces["MU/P2-A"] = .success(space("Sala de música"))
        let model = ScheduleModel(service: StubSchedule(), map: map)
        let day = lesson(room: "P2-A")
        XCTAssertEqual(model.roomLine(of: day, compact: true), "Salón P2-A")
        XCTAssertEqual(model.roomLine(of: day, compact: false), "Salón P2-A · Sede Principal")
        await model.rooms.ensure(day: [day])
        XCTAssertEqual(model.roomLine(of: day, compact: true), "Sala de música")
        XCTAssertEqual(model.roomLine(of: day, compact: false), "Sala de música · Sede Principal")
    }

    // MARK: one question, whoever asks

    /// A map that holds its answer until it is released, and counts what it was asked. Everything
    /// is on the main actor, so the count and the gate are never touched from two threads; once
    /// released, the gate stays open for whoever arrives later.
    @MainActor
    private final class Held: MapService {
        private(set) var asked = 0
        private var open = false
        private var waiting: [CheckedContinuation<Void, Never>] = []
        let detail: SpaceDetail
        init(_ detail: SpaceDetail) { self.detail = detail }
        func release() {
            open = true
            waiting.forEach { $0.resume() }
            waiting = []
        }
        func space(room: String, buildingCode: String) async throws -> SpaceDetail {
            asked += 1
            if !open { await withCheckedContinuation { waiting.append($0) } }
            return detail
        }
        func buildings() async throws -> [Building] { [] }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    }

    /// Waits until the map has been asked `count` times, not a number of yields.
    private func waitUntilAsked(_ map: Held, _ count: Int) async {
        for _ in 0..<2000 where map.asked < count { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(map.asked, count)
    }

    func testTwoAsksAtOnceMakeOneRequestAndBothSeeTheName() async {
        let map = Held(space("Sala de música"))
        let rooms = RoomNames(map: map)
        let day = [lesson(room: "P2-A")]
        let first = Task { await rooms.ensure(day: day) }
        await waitUntilAsked(map, 1)
        let second = Task { await rooms.ensure(day: day) }
        await Task.yield()
        map.release()
        await first.value
        await second.value
        XCTAssertEqual(map.asked, 1)
        XCTAssertEqual(rooms.name(for: day[0]), "Sala de música")
    }

    func testCancellingTheFirstAskerDoesNotLeaveTheSecondWithoutTheName() async {
        let map = Held(space("Sala de música"))
        let rooms = RoomNames(map: map)
        let day = [lesson(room: "P2-A")]
        let first = Task { await rooms.ensure(day: day) }
        await waitUntilAsked(map, 1)
        let second = Task { await rooms.ensure(day: day) }
        await Task.yield()
        first.cancel()
        map.release()
        await first.value
        await second.value
        XCTAssertEqual(map.asked, 1)
        XCTAssertEqual(rooms.name(for: day[0]), "Sala de música")
    }

    // MARK: when a view asks again

    func testTheAskKeyChangesWhenARoomOrABuildingMovesEvenInOneBuilding() {
        let before = RoomNames.askKey([lesson(room: "P2-A")])
        XCTAssertNotEqual(before, RoomNames.askKey([lesson(room: "P2-B")]), "SINU moved the class of room")
        XCTAssertNotEqual(before, RoomNames.askKey([lesson(room: "P2-A", building: "EC")]), "and of building")
        XCTAssertEqual(before, RoomNames.askKey([lesson(room: "P2-A"), lesson(room: "P2-A")]), "the same room twice is one")
        XCTAssertEqual(RoomNames.askKey([lesson(room: "405"), lesson(room: nil)]), "", "doors and no room ask nothing")
    }
}
