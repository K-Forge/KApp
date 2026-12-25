import XCTest
@testable import KApp

/// The floor as a list, for VoiceOver and large text. Spaces are invented here: the list names
/// no building, floor or room.
final class FloorListingTests: XCTestCase {

    private func space(
        _ code: String, _ name: String, door: String? = nil, type: String? = "Aula", category: String? = "TEACHING",
        aliases: [String] = [], drawn: Bool = true
    ) -> FloorSpace {
        FloorSpace(
            code: code, name: name, typeCode: "T", doorCode: door, typeName: type, aliases: aliases, category: category,
            shape: drawn ? MapFixtures.square(0, 0, 10) : []
        )
    }

    private func plan(_ spaces: FloorSpace...) -> FloorPlan {
        FloorPlan(code: "P1", level: 1, name: "Piso 1", width: 100, height: 100, spaces: spaces)
    }

    func testEverySpaceIsListedDrawnOrNot() {
        let floor = plan(space("a", "Uno"), space("b", "Dos", drawn: false))
        let rows = FloorListing.sections(floor).flatMap(\.rows)
        XCTAssertEqual(rows.map(\.title).sorted(), ["Dos", "Uno"])
        XCTAssertEqual(rows.first { $0.title == "Dos" }?.drawn, false)
        XCTAssertEqual(rows.first { $0.title == "Uno" }?.drawn, true)
    }

    func testTheTitleIsTheDoorCodeElseTheNameNeverTheCode() {
        let floor = plan(space("GENERATED-01", "Laboratorio", door: "503-S"), space("GENERATED-02", "Biblioteca"))
        let titles = FloorListing.sections(floor).flatMap(\.rows).map(\.title)
        XCTAssertTrue(titles.contains("503-S"))
        XCTAssertTrue(titles.contains("Biblioteca"))
        XCTAssertFalse(titles.contains { $0.hasPrefix("GENERATED") })
        XCTAssertEqual(FloorListing.sections(floor).flatMap(\.rows).first { $0.title == "503-S" }?.name, "Laboratorio")
    }

    func testRowsAreOrderedByNameWithNumbersAsNumbers() {
        let floor = plan(space("a", "Aula 10"), space("b", "Aula 2"), space("c", "Aula 1"))
        XCTAssertEqual(FloorListing.sections(floor)[0].rows.map(\.title), ["Aula 1", "Aula 2", "Aula 10"])
    }

    func testSectionsFollowTheContractsCategoriesAndAnUnknownOneIsOtherSpaces() {
        let floor = plan(
            space("a", "Café", category: "SOCIAL"), space("b", "Aula", category: "TEACHING"),
            space("c", "Jardín", category: "GREENERY"), space("d", "Sin categoría", category: nil)
        )
        let sections = FloorListing.sections(floor)
        XCTAssertEqual(sections.map(\.title), ["Docencia", "Bienestar y social", "Otros espacios"])
        XCTAssertEqual(sections.last?.rows.count, 2)
    }

    func testSpacesNobodyHasIdentifiedAreKeptApartAtTheEndAndCounted() {
        let floor = plan(
            space("a", "Aula"), space("b", "Sin identificar", category: "OTHER"),
            space("c", "Sin identificar", category: "OTHER", drawn: false), space("d", "Sin identificar", door: "214", category: "OTHER")
        )
        let sections = FloorListing.sections(floor)
        XCTAssertEqual(sections.map(\.title), ["Docencia", "Otros espacios", "Sin identificar"])
        XCTAssertEqual(sections.last?.rows.count, 2)
        XCTAssertEqual(sections.last?.unidentified, true)
        XCTAssertEqual(sections[1].rows.map(\.title), ["214"], "a door with a number is identified enough to be found")
    }

    func testSearchMatchesDoorCodeNameTypeAndAliasIgnoringCaseAndAccents() {
        let floor = plan(
            space("a", "Laboratorio de Interactividad", door: "302", aliases: ["interactividad"]),
            space("b", "Cafetería", type: "Cafetería", category: "SOCIAL"), space("c", "Oficina", type: "Dirección", category: "OFFICE")
        )
        func found(_ query: String) -> [String] { FloorListing.sections(floor, query: query).flatMap(\.rows).map(\.title).sorted() }
        XCTAssertEqual(found("302"), ["302"])
        XCTAssertEqual(found("INTERACTIVIDAD"), ["302"])
        XCTAssertEqual(found("cafeteria"), ["Cafetería"])
        XCTAssertEqual(found("direccion"), ["Oficina"])
        XCTAssertEqual(found("  "), ["302", "Cafetería", "Oficina"])
        XCTAssertEqual(found("zzz"), [])
    }

    func testTheTypeIsShownAsTheAPINamesItNeverAsACode() {
        let floor = plan(space("a", "Algo", type: nil))
        XCTAssertNil(FloorListing.sections(floor)[0].rows[0].kind)
        XCTAssertEqual(FloorListing.sections(plan(space("a", "Algo", type: "Aula")))[0].rows[0].kind, "Aula")
    }

    func testATypeThatRepeatsTheTitleOrTheNameIsNotSaidTwice() {
        let floor = plan(
            space("a", "Recepción", type: "recepcion"), space("b", "Ventanilla", door: "101", type: "VENTANILLA"),
            space("c", "Aula 3", type: "Aula")
        )
        let rows = FloorListing.sections(floor).flatMap(\.rows)
        func kind(_ title: String) -> String? { rows.first { $0.title == title }?.kind }
        XCTAssertNil(kind("Recepción"))
        XCTAssertNil(kind("101"), "same as the name, ignoring case")
        XCTAssertEqual(kind("Aula 3"), "Aula")
    }

    func testAFloorWithNoSpacesHasNoSections() {
        XCTAssertTrue(FloorListing.sections(plan()).isEmpty)
    }

    func testARealFloorListsEverySpaceItHas() throws {
        let floor = try JSONDecoder().decode(FloorPlan.self, from: MapFixtures.demo("buildings/EC/floors/P1.json"))
        XCTAssertEqual(FloorListing.sections(floor).flatMap(\.rows).count, floor.spaces.count)
        XCTAssertEqual(FloorListing.sections(floor).flatMap(\.rows).filter { !$0.drawn }.count, floor.unplaced.count)
    }

    func testAliasesAreReadFromTheAPI() throws {
        let json = #"{"code":"a","name":"X","typeCode":"T","aliases":["uno","dos"]}"#
        XCTAssertEqual(try JSONDecoder().decode(FloorSpace.self, from: Data(json.utf8)).aliases, ["uno", "dos"])
        XCTAssertEqual(try JSONDecoder().decode(FloorSpace.self, from: Data(#"{"code":"a","name":"X","typeCode":"T"}"#.utf8)).aliases, [])
    }
}
