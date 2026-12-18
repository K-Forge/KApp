import XCTest
@testable import KApp

/// The JSON of docs/api/schedule.openapi.yaml 2.0.2 and docs/api/map.openapi.yaml, as it arrives.
final class ScheduleContractTests: XCTestCase {

    func testAWeekWithRoomAndBuildingNullsDecodes() throws {
        let json = """
        {"weekStart":"2026-09-21","weekEnd":"2026-09-27","days":{
          "MONDAY":[{"sectionCode":"4127","sinuCode":"59035","pensumItemCode":null,
            "courseName":"DESARROLLO DE APLICACIONES MÓVILES","group":"51","professor":"GÓMEZ",
            "startTime":"18:15","endTime":"20:30","blocks":3,"sede":"Sede Principal",
            "buildingCode":null,"room":null,"color":"#539392"}],
          "TUESDAY":[],"WEDNESDAY":[],"THURSDAY":[],"FRIDAY":[],"SATURDAY":[],"SUNDAY":[]}}
        """
        let week = try JSONDecoder().decode(WeekAgenda.self, from: Data(json.utf8))
        let monday = week.classes(onWeekday: 0)
        XCTAssertEqual(monday.count, 1)
        XCTAssertNil(monday[0].room)
        XCTAssertNil(monday[0].buildingCode)
        XCTAssertTrue(week.classes(onWeekday: 1).isEmpty)
        XCTAssertTrue(week.classes(onWeekday: 9).isEmpty)
    }

    func testASpaceKeepsTheDoorCodeAndTheBuildingName() throws {
        let json = """
        {"id":"s1","code":"612","doorCode":"612","name":"Aula 612","typeName":"Aula","capacity":30,
         "effectiveAccessibility":"STEP_FREE","buildingCode":"EC","campus":"Sede Principal",
         "floorCode":"P6","floorLevel":6,"aliases":[],"doors":[],
         "floor":{"code":"P6","level":6,"name":"Piso 6"},
         "building":{"id":"b1","code":"EC","name":"Edificio Central","campus":"Sede Principal",
                     "aliases":[],"wings":[]}}
        """
        let space = try JSONDecoder().decode(SpaceDetail.self, from: Data(json.utf8))
        XCTAssertEqual(space.doorCode, "612")
        XCTAssertEqual(space.building.name, "Edificio Central")
        XCTAssertEqual(space.floor.name, "Piso 6")
        XCTAssertEqual(space.effectiveAccessibility, "STEP_FREE")
    }

    func testARoomWithASlashNeverReachesThePath() async {
        let service = await RemoteMapService(client: APIClient(environment: .mock))
        do {
            _ = try await service.space(room: "../users", buildingCode: "EC")
            XCTFail("a room with a slash must be refused")
        } catch {
            XCTAssertEqual(error as? APIError, .badRequest(nil))
        }
    }
}
