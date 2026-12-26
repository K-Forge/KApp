import Foundation
@testable import KApp

/// What the map tests read: Kotlin's demo assets, which are map-service's seeds, found by path so
/// both clients are tested on the same floors.
enum MapFixtures {
    static let demoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api/map")

    static func demo(_ path: String) throws -> Data {
        try Data(contentsOf: demoRoot.appendingPathComponent(path))
    }

    static func buildings() throws -> [Building] {
        try JSONDecoder().decode([Building].self, from: demo("buildings.json"))
    }

    static func square(_ x: Int, _ y: Int, _ side: Int) -> [MapPoint] {
        [MapPoint(x: x, y: y), MapPoint(x: x + side, y: y), MapPoint(x: x + side, y: y + side), MapPoint(x: x, y: y + side)]
    }

    static func space(_ shape: [MapPoint], code: String = "x") -> FloorSpace {
        FloorSpace(code: code, name: "x", typeCode: "OTHER", shape: shape)
    }

    static let p1 = FloorPlan(code: "P1", level: 1, name: "Piso 1", width: 100, height: 100, version: 3)
}

/// A map that answers floors from a script, and remembers what it was asked.
@MainActor
final class ScriptedMap: MapService {
    var answers: [Result<Conditional<FloorPlan>, APIError>]
    private(set) var sent: [String?] = []

    init(_ answers: Result<Conditional<FloorPlan>, APIError>...) { self.answers = answers }

    func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
        sent.append(etag)
        return try (answers.count > 1 ? answers.removeFirst() : answers[0]).get()
    }

    func buildings() async throws -> [Building] { [] }
    func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
    func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
    func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
    func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
}
