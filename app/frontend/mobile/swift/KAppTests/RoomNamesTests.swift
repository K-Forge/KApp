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

    func testTheRoomLineIsTheSameTableAsAndroid() {
        XCTAssertEqual(RoomText.text(room: nil, name: nil, place: "Sede Principal"), "Sin salón asignado")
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
}
