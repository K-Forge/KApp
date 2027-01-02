import Foundation

// Shapes from docs/api/map.openapi.yaml (3.10.0), as far as Mapa and the floor renderer read them.
// The renderer knows no building, floor or room: it draws what these hold.

/// `Building`, as Mapa's list reads it: what `GET /api/map/buildings` answers, ordered by code. The
/// code is the one a class's room carries in the timetable.
struct Building: Decodable, Equatable, Identifiable {
    let code: String
    let name: String
    let campus: String
    /// Its street address as people write it. Absent when nobody has said.
    let address: String?
    let floors: [BuildingFloor]
    /// The wings the building declares, each with the name people use. Empty when it declares none
    /// or the answer does not carry them.
    let wings: [BuildingWing]
    /// The building from above, part by part, as the cadastre records it. Empty when nobody has taken it from there.
    let footprint: [FootprintPart]

    var id: String { code }

    init(
        code: String, name: String, campus: String, address: String? = nil, floors: [BuildingFloor] = [], wings: [BuildingWing] = [],
        footprint: [FootprintPart] = []
    ) {
        self.code = code
        self.name = name
        self.campus = campus
        self.address = address
        self.floors = floors
        self.wings = wings
        self.footprint = footprint
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        code = try values.decode(String.self, forKey: .code)
        name = try values.decode(String.self, forKey: .name)
        campus = try values.decode(String.self, forKey: .campus)
        address = try values.decodeIfPresent(String.self, forKey: .address)
        floors = try values.decode([BuildingFloor].self, forKey: .floors)
        // Read forgivingly: a missing or odd `wings` is no wings, never a building that fails to load.
        wings = (try? values.decodeIfPresent([BuildingWing].self, forKey: .wings)) ?? []
        // The same for the footprint: without a readable one there is no drawing of it, and nothing else changes.
        footprint = (try? values.decodeIfPresent([FootprintPart].self, forKey: .footprint)) ?? []
    }

    private enum Keys: String, CodingKey { case code, name, campus, address, floors, wings, footprint }
}

/// One part of a building from above: its closed outline, `[lon, lat]` point by point.
struct FootprintPart: Codable, Equatable {
    let ring: [[Double]]
}

/// `Ground`, as much as Inicio's map draws: the city blocks around a campus and who to credit for them.
struct CampusGround: Codable, Equatable {
    let campus: String
    /// To be shown wherever the data is (CC BY 4.0).
    let source: String
    let blocks: [[[Double]]]
    /// Where cars go, and the streets by name: Mapa's campus draws them.
    var roadways: [[[Double]]]?
    var streets: [CampusStreet]?
}

/// A named street: its name and the line along it.
struct CampusStreet: Codable, Equatable {
    let name: String
    let path: [[Double]]
}

/// A wing of a building: `code` is what the doors and directions carry, `name` what a person says.
struct BuildingWing: Decodable, Equatable {
    let code: String
    let name: String
}

/// One level of a building: a basement, a mezzanine and a terrace count as levels too. `level` only
/// orders them, and is decimal so a mezzanine sits between its floors.
struct BuildingFloor: Decodable, Equatable, Identifiable {
    let code: String
    let name: String
    let level: Double

    var id: String { code }

    init(code: String, name: String, level: Double = 0) {
        self.code = code
        self.name = name
        self.level = level
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        code = try values.decode(String.self, forKey: .code)
        name = try values.decode(String.self, forKey: .name)
        level = try values.decodeIfPresent(Double.self, forKey: .level) ?? 0
    }

    private enum Keys: String, CodingKey { case code, name, level }
}

/// `FloorDetail`: what `GET /api/map/buildings/{code}/floors/{floorCode}` answers. A drawing
/// `width` x `height` units, origin at the top left, `y` down. Units are not metres and differ from
/// floor to floor.
struct FloorPlan: Decodable, Equatable {
    let code: String
    let level: Double
    let name: String
    let width: Int
    let height: Int
    /// The building's walls around the floor. Empty until somebody traces them.
    let outline: [MapPoint]
    let corridors: [FloorCorridor]
    /// Every space on the floor, placed or not.
    let spaces: [FloorSpace]
    let version: Int

    init(
        code: String, level: Double, name: String, width: Int, height: Int, outline: [MapPoint] = [],
        corridors: [FloorCorridor] = [], spaces: [FloorSpace] = [], version: Int = 0
    ) {
        self.code = code
        self.level = level
        self.name = name
        self.width = width
        self.height = height
        self.outline = outline
        self.corridors = corridors
        self.spaces = spaces
        self.version = version
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        code = try values.decode(String.self, forKey: .code)
        level = try values.decodeIfPresent(Double.self, forKey: .level) ?? 0
        name = try values.decode(String.self, forKey: .name)
        width = try values.decode(Int.self, forKey: .width)
        height = try values.decode(Int.self, forKey: .height)
        outline = (try? values.decodeIfPresent([MapPoint].self, forKey: .outline)) ?? []
        corridors = (try? values.decodeIfPresent([FloorCorridor].self, forKey: .corridors)) ?? []
        spaces = try values.decodeIfPresent([FloorSpace].self, forKey: .spaces) ?? []
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 0
    }

    private enum Keys: String, CodingKey { case code, level, name, width, height, outline, corridors, spaces, version }

    /// The spaces with a shape to draw. The others are listed beside the drawing.
    var placed: [FloorSpace] { spaces.filter { $0.shape.count >= 3 } }

    /// The spaces on the floor that are not drawn yet: listed beside the drawing, never dropped.
    var unplaced: [FloorSpace] { spaces.filter { $0.shape.count < 3 } }

    /// The placed space under the drawing point (`x`, `y`), or nil when there is none. Where shapes
    /// overlap, the smallest wins: a room drawn over a bigger one is the one meant.
    func spaceAt(x: Double, y: Double) -> FloorSpace? {
        placed.filter { $0.contains(x: x, y: y) }
            .min { ($0.box?.area ?? 0) < ($1.box?.area ?? 0) }
    }

    /// The part of the drawing there is something on: the outline's box once it is traced, else the
    /// box around every placed space, else the whole drawing. What the screen is fitted to, so a
    /// floor drawn in a corner of a large photograph still fills the view.
    var drawnBounds: MapBounds {
        let points = outline.count >= 3 ? outline : placed.flatMap(\.shape)
        return MapBounds(around: points) ?? MapBounds(x: 0, y: 0, width: width, height: height)
    }
}

/// A point on a floor's drawing, in the floor's own units.
struct MapPoint: Decodable, Equatable {
    let x: Int
    let y: Int
}

/// The rectangle around a shape, in the floor's units.
struct MapBounds: Decodable, Equatable {
    let x: Int
    let y: Int
    let width: Int
    let height: Int

    var centreX: Double { Double(x) + Double(width) / 2 }
    var centreY: Double { Double(y) + Double(height) / 2 }
    var area: Int { width * height }

    init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The box around `points`, or nil when there are none.
    init?(around points: [MapPoint]) {
        guard let left = points.map(\.x).min(), let top = points.map(\.y).min(),
              let right = points.map(\.x).max(), let bottom = points.map(\.y).max() else { return nil }
        self.init(x: left, y: top, width: right - left, height: bottom - top)
    }
}

/// A door: the stretch of its space's outline it takes up, jamb to jamb.
struct SpaceDoor: Decodable, Equatable {
    let from: MapPoint
    let to: MapPoint
}

/// A walkable route across the floor, through points in walking order.
struct FloorCorridor: Decodable, Equatable {
    let code: String
    let path: [MapPoint]

    init(code: String, path: [MapPoint] = []) {
        self.code = code
        self.path = path
    }
}

/// A space on the floor. Colours come from `category` and icons from `typeCode`, never from `code`,
/// which is not for display either: the label is `doorCode`, else `name`.
///
/// Reading is forgiving on purpose: one space with a shape or a category this client does not
/// understand is still a space, drawn as far as it can be, and never fails the whole floor.
struct FloorSpace: Decodable, Equatable {
    let code: String
    let name: String
    let typeCode: String
    let doorCode: String?
    let typeName: String?
    /// Other names people use for the space: what a search by name also matches.
    let aliases: [String]
    /// One of the contract's closed list. A value this client does not know is drawn as `OTHER`.
    let category: String?
    /// The corners in order. Empty while the space is inventoried but not drawn.
    let shape: [MapPoint]
    let bounds: MapBounds?
    let doors: [SpaceDoor]
    /// Where the label and icon go: the point inside `shape` farthest from its walls (map 3.7.0).
    let labelPoint: MapPoint?

    init(
        code: String, name: String, typeCode: String, doorCode: String? = nil, typeName: String? = nil,
        aliases: [String] = [], category: String? = nil, shape: [MapPoint] = [], bounds: MapBounds? = nil, doors: [SpaceDoor] = [],
        labelPoint: MapPoint? = nil
    ) {
        self.code = code
        self.name = name
        self.typeCode = typeCode
        self.doorCode = doorCode
        self.typeName = typeName
        self.aliases = aliases
        self.category = category
        self.shape = shape
        self.bounds = bounds
        self.doors = doors
        self.labelPoint = labelPoint
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        code = try values.decode(String.self, forKey: .code)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        typeCode = try values.decodeIfPresent(String.self, forKey: .typeCode) ?? ""
        doorCode = try? values.decodeIfPresent(String.self, forKey: .doorCode)
        typeName = try? values.decodeIfPresent(String.self, forKey: .typeName)
        aliases = (try? values.decodeIfPresent([String].self, forKey: .aliases)) ?? []
        category = try? values.decodeIfPresent(String.self, forKey: .category)
        shape = (try? values.decodeIfPresent([MapPoint].self, forKey: .shape)) ?? []
        bounds = try? values.decodeIfPresent(MapBounds.self, forKey: .bounds)
        doors = (try? values.decodeIfPresent([SpaceDoor].self, forKey: .doors)) ?? []
        labelPoint = try? values.decodeIfPresent(MapPoint.self, forKey: .labelPoint)
    }

    private enum Keys: String, CodingKey {
        case code, name, typeCode, doorCode, typeName, aliases, category, shape, bounds, doors, labelPoint
    }

    /// Whether the drawing point (`x`, `y`) is inside `shape`, by even-odd ray casting.
    func contains(x: Double, y: Double) -> Bool {
        guard shape.count >= 3 else { return false }
        var inside = false
        for i in shape.indices {
            let a = shape[i]
            let b = shape[(i + shape.count - 1) % shape.count]
            if (Double(a.y) > y) != (Double(b.y) > y),
               x < Double(b.x - a.x) * (y - Double(a.y)) / Double(b.y - a.y) + Double(a.x) {
                inside.toggle()
            }
        }
        return inside
    }

    /// `bounds`, or worked out from `shape` when the answer leaves it out.
    var box: MapBounds? { bounds ?? MapBounds(around: shape) }
}

extension Building {
    /// The floor Mapa opens on: the lowest at or above the street, or the lowest one if none is.
    var startFloor: BuildingFloor? {
        floors.filter { $0.level >= 0 }.min { $0.level < $1.level }
            ?? floors.min { $0.level < $1.level }
    }
}
