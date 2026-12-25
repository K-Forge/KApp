import Foundation

// `GET /api/map/directions` (map 3.10, ADR 0011): steps, never sentences. The app writes them
// (`DirectionsText`) and says only what the map knows. Every enum is read forgivingly, so a value
// the contract adds later reaches the screen instead of failing the whole read.

/// How exactly the map knows the room, from the most to the least.
enum Precision: CaseIterable { case room, wing, floor, building }

/// Whether the room can be reached without stairs. `unknown` is what nobody has checked.
enum StepFree { case yes, no, unknown }

/// The walk between two buildings: both numbers are estimates, from their footprints.
struct Walk: Equatable {
    let metres: Int
    let minutes: Int
}

/// The room asked for. Show `doorCode`, or `name` without one: never `spaceCode`.
struct Destination: Equatable {
    let spaceCode: String
    let doorCode: String?
    let name: String
    let buildingName: String
    let address: String?
    let floorName: String?
    let wing: String?
}

struct Entrance: Equatable { let name: String }

/// One way between two floors, named by the map. `typeCode` only tells a lift from a stair; the name is the map's.
struct VerticalOption: Equatable {
    let typeCode: String
    let name: String
}

enum DirectionStep: Equatable {
    case walkToBuilding(address: String?)
    case enter(floorName: String?, entrances: [Entrance])
    case takeVertical(fromFloorName: String?, toFloorName: String?, options: [VerticalOption])
    case findSpace(floorName: String?, wing: String?)
    /// A `kind` this version does not know: shown as such, never dropped silently, never guessed.
    case unknown(kind: String)
}

struct Directions: Equatable, Decodable {
    let destination: Destination
    let precision: Precision
    let walk: Walk?
    let steps: [DirectionStep]
    let stepFree: StepFree

    init(destination: Destination, precision: Precision, walk: Walk? = nil, steps: [DirectionStep], stepFree: StepFree) {
        self.destination = destination
        self.precision = precision
        self.walk = walk
        self.steps = steps
        self.stepFree = stepFree
    }

    init(from decoder: Decoder) throws {
        let dto = try DirectionsDTO(from: decoder)
        let room = dto.destination
        func clean(_ text: String?) -> String? { text.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
        destination = Destination(
            spaceCode: room.spaceCode, doorCode: clean(room.doorCode), name: room.name, buildingName: room.buildingName,
            address: clean(room.buildingAddress), floorName: room.floorName, wing: clean(room.wing)
        )
        precision = switch dto.precision { case "ROOM": .room; case "WING": .wing; case "FLOOR": .floor; default: .building }
        stepFree = switch dto.stepFree { case "YES": .yes; case "NO": .no; default: .unknown }
        walk = dto.walk.map { Walk(metres: $0.metres, minutes: $0.minutes) }
        steps = dto.steps.map { step in
            switch step.kind {
            case "WALK_TO_BUILDING": .walkToBuilding(address: clean(step.address))
            case "ENTER": .enter(floorName: step.floorName, entrances: (step.entrances ?? []).map { Entrance(name: $0.name) })
            case "TAKE_VERTICAL":
                .takeVertical(
                    fromFloorName: step.fromFloorName, toFloorName: step.toFloorName,
                    options: (step.options ?? []).map { VerticalOption(typeCode: $0.typeCode ?? "", name: $0.name) }
                )
            case "FIND_SPACE": .findSpace(floorName: step.floorCode == nil ? nil : room.floorName, wing: step.wing)
            default: .unknown(kind: step.kind)
            }
        }
    }
}

private struct DirectionsDTO: Decodable {
    struct Room: Decodable {
        let spaceCode: String
        let doorCode: String?
        let name: String
        let buildingName: String
        let buildingAddress: String?
        let floorName: String?
        let wing: String?
    }
    struct WalkDTO: Decodable { let metres: Int; let minutes: Int }
    struct Step: Decodable {
        struct EntranceDTO: Decodable { let name: String }
        struct OptionDTO: Decodable { let typeCode: String?; let name: String }
        let kind: String
        let address: String?
        let floorName: String?
        let entrances: [EntranceDTO]?
        let fromFloorName: String?
        let toFloorName: String?
        let options: [OptionDTO]?
        let floorCode: String?
        let wing: String?
    }
    let destination: Room
    let precision: String
    let walk: WalkDTO?
    let steps: [Step]
    let stepFree: String
}
