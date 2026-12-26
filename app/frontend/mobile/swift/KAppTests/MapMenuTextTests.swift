import XCTest
@testable import KApp

/// The words of Mapa's building menu and of the class sheet when the room cannot be placed (#468,
/// rows 2 and 3): the same as Android's.
final class MapMenuTextTests: XCTestCase {

    private func building(address: String?, floors: Int) -> Building {
        Building(
            code: "EC", name: "Edificio Central", campus: "Sede Principal", address: address,
            floors: (1...max(floors, 1)).prefix(floors).map { BuildingFloor(code: "P\($0)", name: "Piso \($0)", level: Double($0)) }
        )
    }

    func testTheLevelsAreSaidInTheSingularWhenThereIsOne() {
        XCTAssertEqual(BuildingText.levels(1), "1 nivel")
        XCTAssertEqual(BuildingText.levels(6), "6 niveles")
    }

    func testTheMenuRowSaysTheNameAndTheLevels() {
        XCTAssertEqual(BuildingText.menuTitle(building(address: "Cl. 62 # 9-81", floors: 6)), "Edificio Central · 6 niveles")
    }

    func testTheChosenBuildingSaysItsAddressAndItsLevelsEachOnItsOwnLine() {
        XCTAssertEqual(BuildingText.detailLines(building(address: "Cl. 62 # 9-81", floors: 6)), ["Cl. 62 # 9-81", "6 niveles"])
        XCTAssertEqual(BuildingText.detailLines(building(address: nil, floors: 1)), ["1 nivel"], "no address is not made up")
    }

    // MARK: wings

    private func decode(_ json: String) throws -> Building {
        try JSONDecoder().decode(Building.self, from: Data(json.utf8))
    }

    func testABuildingReadsItsWingsAndToleratesNotHavingThem() throws {
        let with = try decode(#"{"code":"EC","name":"Edificio Central","campus":"X","floors":[],"wings":[{"code":"C","name":"Ala central"}]}"#)
        XCTAssertEqual(with.wings, [BuildingWing(code: "C", name: "Ala central")])
        let without = try decode(#"{"code":"EC","name":"Edificio Central","campus":"X","floors":[]}"#)
        XCTAssertEqual(without.wings, [])
        let odd = try decode(#"{"code":"EC","name":"Edificio Central","campus":"X","floors":[],"wings":"none"}"#)
        XCTAssertEqual(odd.wings, [], "an odd wings is no wings, not a building that fails")
    }

    @MainActor
    func testTheWingIsSaidByItsNameAndByItsCodeWhenTheBuildingDoesNotNameIt() throws {
        let directions = try JSONDecoder().decode(Directions.self, from: MapFixtures.demo("directions/EC-405.json"))
        let target = SpaceTarget(buildingCode: "EC", floorCode: "P4", code: "405")
        let named = DirectionsModel(map: StubMap(), target: target, wings: [BuildingWing(code: "C", name: "Ala central")])
        XCTAssertEqual(named.wingName(of: directions), "Ala central")
        XCTAssertTrue(directions.lines(stepFreeAsked: false, wingName: named.wingName(of: directions)).steps.last?.contains("Piso 4, Ala central") == true)
        let unnamed = DirectionsModel(map: StubMap(), target: target, wings: [BuildingWing(code: "O", name: "Ala occidental")])
        XCTAssertNil(unnamed.wingName(of: directions), "another wing's name is not this one's")
        XCTAssertTrue(directions.lines(stepFreeAsked: false, wingName: nil).steps.last?.contains("ala C") == true, "the code, as before")
        let none = DirectionsModel(map: StubMap(), target: target)
        XCTAssertNil(none.wingName(of: directions), "a building without wings")
    }

    func testTheUnplacedCasesOfTheClassSheetUseAndroidsSentences() {
        XCTAssertEqual(ClassSheetText.noRoom, "SINU todavía no tiene un salón asignado para esta clase en estas fechas.")
        XCTAssertEqual(ClassSheetText.notMapped, "Esta sede todavía no está en el mapa.")
        XCTAssertEqual(ClassSheetText.notOnMap, "Este salón todavía no está en el mapa.")
        XCTAssertEqual(ClassSheetText.failed, "No pudimos buscar el salón en el mapa.")
    }
}
