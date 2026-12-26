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

    func testTheChosenBuildingSaysItsAddressWhenThereIsOne() {
        XCTAssertEqual(BuildingText.addressLine(building(address: "Cl. 62 # 9-81", floors: 6)), "Cl. 62 # 9-81 · 6 niveles")
        XCTAssertEqual(BuildingText.addressLine(building(address: nil, floors: 1)), "1 nivel", "no address is not made up")
    }

    func testTheUnplacedCasesOfTheClassSheetUseAndroidsSentences() {
        XCTAssertEqual(ClassSheetText.noRoom, "SINU todavía no tiene un salón asignado para esta clase en estas fechas.")
        XCTAssertEqual(ClassSheetText.notMapped, "Esta sede todavía no está en el mapa.")
        XCTAssertEqual(ClassSheetText.notOnMap, "Este salón todavía no está en el mapa.")
        XCTAssertEqual(ClassSheetText.failed, "No pudimos buscar el salón en el mapa.")
    }
}
