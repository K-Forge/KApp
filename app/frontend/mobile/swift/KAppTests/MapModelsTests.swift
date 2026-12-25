import XCTest
@testable import KApp

/// What a floor is fitted to on screen and which space a tap lands on: the same cases as Kotlin's
/// `FloorPlanTest`, `BuildingTest` and `DemoFloorsTest`, so both clients agree.
final class MapModelsTests: XCTestCase {

    private typealias F = MapFixtures

    func testATapLandsOnTheSpaceWhoseShapeItIsInNotOnItsBox() {
        // An L: the box's top right corner is outside the shape.
        let l = [(0, 0), (100, 0), (100, 50), (50, 50), (50, 100), (0, 100)].map { MapPoint(x: $0.0, y: $0.1) }
        let floor = FloorPlan(code: "P1", level: 1, name: "Piso 1", width: 200, height: 200, spaces: [F.space(l, code: "L")])
        XCTAssertEqual(floor.spaceAt(x: 25, y: 75)?.code, "L")
        XCTAssertNil(floor.spaceAt(x: 75, y: 75))
        XCTAssertNil(floor.spaceAt(x: 150, y: 10))
    }

    func testWhereShapesOverlapTheSmallestWinsAndASpaceNotDrawnIsNeverHit() {
        let floor = FloorPlan(
            code: "P1", level: 1, name: "Piso 1", width: 400, height: 400,
            spaces: [F.space(F.square(0, 0, 300), code: "hall"), F.space(F.square(100, 100, 50), code: "kiosk"), F.space([], code: "none")]
        )
        XCTAssertEqual(floor.spaceAt(x: 120, y: 120)?.code, "kiosk")
        XCTAssertEqual(floor.spaceAt(x: 20, y: 20)?.code, "hall")
    }

    func testWithoutAnOutlineTheDrawnPartIsTheBoxAroundThePlacedSpaces() {
        let floor = FloorPlan(
            code: "P2", level: 2, name: "Piso 2", width: 2400, height: 2320,
            spaces: [F.space(F.square(200, 400, 100)), F.space(F.square(2000, 2000, 100)), F.space([])]
        )
        XCTAssertEqual(floor.drawnBounds, MapBounds(x: 200, y: 400, width: 1900, height: 1700))
    }

    func testATracedOutlineWinsOverTheSpaces() {
        let floor = FloorPlan(
            code: "P1", level: 1, name: "Piso 1", width: 2400, height: 2320,
            outline: F.square(100, 100, 2000), spaces: [F.space(F.square(200, 400, 100))]
        )
        XCTAssertEqual(floor.drawnBounds, MapBounds(x: 100, y: 100, width: 2000, height: 2000))
    }

    func testTheSpacesNotDrawnYetAreKeptApartNeverDropped() {
        let drawn = F.space(F.square(0, 0, 10)), notYet = F.space([])
        let floor = FloorPlan(code: "P3", level: 3, name: "Piso 3", width: 100, height: 100, spaces: [drawn, notYet])
        XCTAssertEqual(floor.placed, [drawn])
        XCTAssertEqual(floor.unplaced, [notYet])
    }

    func testAFloorWithNothingDrawnIsItsWholeDrawing() {
        let floor = FloorPlan(code: "S1", level: -1, name: "Sótano", width: 1525, height: 629)
        XCTAssertEqual(floor.drawnBounds, MapBounds(x: 0, y: 0, width: 1525, height: 629))
    }

    // MARK: The campus's buildings

    func testTheCampusBuildingsComeOrderedByCode() throws {
        XCTAssertEqual(
            try F.buildings().map(\.code), ["BI", "CPC1", "CPC2", "EA", "EC", "JAAB", "MU", "RH", "TK"]
        )
    }

    func testEveryBuildingHasANameACampusAndAtLeastOneLevel() throws {
        for building in try F.buildings() {
            XCTAssertFalse(building.name.isEmpty || building.campus.isEmpty, building.code)
            XCTAssertFalse(building.floors.isEmpty, building.code)
        }
    }

    func testTheTimetablesBuildingsAreOnTheListWithTheirLevels() throws {
        let central = try XCTUnwrap(try F.buildings().first { $0.code == "EC" })
        XCTAssertEqual(central.name, "Edificio Central")
        XCTAssertEqual(central.floors.count, 9)
    }

    func testABuildingNobodyHasPlacedHasNoAddress() throws {
        XCTAssertNil(try XCTUnwrap(try F.buildings().first { $0.code == "RH" }).address)
    }

    func testABuildingOpensOnItsLowestFloorAtOrAboveTheStreetElseItsLowestOne() throws {
        let floors = [("S1", -1.0), ("P0", 0), ("MEZZ", 0.5), ("P1", 1)].map { BuildingFloor(code: $0.0, name: $0.0, level: $0.1) }
        XCTAssertEqual(Building(code: "X", name: "X", campus: "X", floors: floors).startFloor?.code, "P0")
        let below = floors.filter { $0.level < 0 }
        XCTAssertEqual(Building(code: "X", name: "X", campus: "X", floors: below).startFloor?.code, "S1")
        XCTAssertNil(Building(code: "X", name: "X", campus: "X").startFloor)
        let central = try XCTUnwrap(try F.buildings().first { $0.code == "EC" })
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(central.startFloor).level, 0)
    }

    // MARK: The demo floors, which are the seeds

    private func demoFloors() throws -> [(String, FloorPlan)] {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: F.demoRoot.appendingPathComponent("buildings"), includingPropertiesForKeys: nil))
        return try files.compactMap { $0 as? URL }.filter { $0.pathExtension == "json" }
            .map { ($0.path, try JSONDecoder().decode(FloorPlan.self, from: Data(contentsOf: $0))) }
    }

    func testEveryLevelOfEveryBuildingHasItsFloor() throws {
        for building in try F.buildings() {
            for level in building.floors {
                let data = try F.demo("buildings/\(building.code)/floors/\(level.code).json")
                XCTAssertEqual(try JSONDecoder().decode(FloorPlan.self, from: data).code, level.code)
            }
        }
    }

    func testEveryPlacedSpaceHasBoundsAndACategoryAndLiesOnItsFloor() throws {
        for (path, floor) in try demoFloors() {
            for space in floor.placed {
                let box = try XCTUnwrap(space.bounds, "\(path) \(space.code)")
                XCTAssertNotNil(space.category, "\(path) \(space.code)")
                XCTAssertTrue(box.x >= 0 && box.y >= 0, "\(path) \(space.code)")
                XCTAssertTrue(box.x + box.width <= floor.width && box.y + box.height <= floor.height, "\(path) \(space.code)")
            }
        }
    }

    func testEveryPlacedSpaceHasItsLabelPointInsideItsShape() throws {
        for (path, floor) in try demoFloors() {
            for space in floor.placed {
                let point = try XCTUnwrap(space.labelPoint, "\(path) \(space.code)")
                XCTAssertTrue(space.contains(x: Double(point.x), y: Double(point.y)), "\(path) \(space.code)")
            }
        }
    }

    func testTheCampusHasFloorsWithSpacesToDraw() throws {
        XCTAssertGreaterThanOrEqual(try demoFloors().filter { !$0.1.placed.isEmpty }.count, 10)
    }

    // MARK: What the client does not know

    func testASpaceOfATypeOrCategoryTheClientNeverSawStillDecodesAndIsKept() throws {
        let json = """
        {"code":"P1","level":1,"name":"Piso 1","width":100,"height":100,"outline":[],"corridors":[],"version":1,
         "spaces":[{"code":"a","name":"Jardín","typeCode":"ROOFTOP_GARDEN","category":"GREENERY",
                    "shape":[{"x":0,"y":0},{"x":10,"y":0},{"x":10,"y":10}],"someNewField":{"x":1}}]}
        """
        let floor = try JSONDecoder().decode(FloorPlan.self, from: Data(json.utf8))
        XCTAssertEqual(floor.spaces.count, 1)
        XCTAssertEqual(floor.spaces[0].typeCode, "ROOFTOP_GARDEN")
        XCTAssertEqual(floor.placed.count, 1)
    }

    func testASpaceWithAShapeThatMakesNoSenseIsListedNotDrawnAndTheFloorStillReads() throws {
        let json = """
        {"code":"P1","level":1,"name":"Piso 1","width":100,"height":100,"outline":[],"corridors":[],"version":1,
         "spaces":[{"code":"ok","name":"A","typeCode":"X","shape":[{"x":0,"y":0},{"x":9,"y":0},{"x":9,"y":9}]},
                   {"code":"odd","name":"B","typeCode":"X","shape":"unknown","doors":[{"from":1}],"labelPoint":7}]}
        """
        let floor = try JSONDecoder().decode(FloorPlan.self, from: Data(json.utf8))
        XCTAssertEqual(floor.placed.map(\.code), ["ok"])
        XCTAssertEqual(floor.unplaced.map(\.code), ["odd"])
    }
}
