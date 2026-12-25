import Foundation

/// `PageResponse`: one page of spaces. An empty page is a normal answer.
struct SpacePage: Decodable, Equatable {
    let content: [SpaceHit]
    let page: Int
    let totalElements: Int
    let last: Bool

    init(content: [SpaceHit] = [], page: Int = 0, totalElements: Int = 0, last: Bool = true) {
        self.content = content
        self.page = page
        self.totalElements = totalElements
        self.last = last
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        content = try values.decodeIfPresent([SpaceHit].self, forKey: .content) ?? []
        page = try values.decodeIfPresent(Int.self, forKey: .page) ?? 0
        totalElements = try values.decodeIfPresent(Int.self, forKey: .totalElements) ?? 0
        last = try values.decodeIfPresent(Bool.self, forKey: .last) ?? true
    }

    private enum Keys: String, CodingKey { case content, page, totalElements, last }
}

/// A `Space` as a search lists it, as far as a result reads it. `code` is the building's internal
/// identifier: it is what the map is asked for the room with, and is never shown.
struct SpaceHit: Decodable, Equatable {
    let code: String
    /// Exactly as printed on the door; absent when the door has no number.
    let doorCode: String?
    let name: String?
    let typeCode: String
    let typeName: String?
    let buildingCode: String
    let floorCode: String
    let shape: [MapPoint]
    let bounds: MapBounds?

    init(
        code: String, doorCode: String? = nil, name: String? = nil, typeCode: String = "OTHER", typeName: String? = nil,
        buildingCode: String, floorCode: String, shape: [MapPoint] = [], bounds: MapBounds? = nil
    ) {
        self.code = code
        self.doorCode = doorCode
        self.name = name
        self.typeCode = typeCode
        self.typeName = typeName
        self.buildingCode = buildingCode
        self.floorCode = floorCode
        self.shape = shape
        self.bounds = bounds
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        code = try values.decode(String.self, forKey: .code)
        doorCode = try values.decodeIfPresent(String.self, forKey: .doorCode)
        name = try values.decodeIfPresent(String.self, forKey: .name)
        typeCode = try values.decodeIfPresent(String.self, forKey: .typeCode) ?? "OTHER"
        typeName = try values.decodeIfPresent(String.self, forKey: .typeName)
        buildingCode = try values.decode(String.self, forKey: .buildingCode)
        floorCode = try values.decode(String.self, forKey: .floorCode)
        shape = try values.decodeIfPresent([MapPoint].self, forKey: .shape) ?? []
        bounds = try? values.decodeIfPresent(MapBounds.self, forKey: .bounds)
    }

    private enum Keys: String, CodingKey {
        case code, doorCode, name, typeCode, typeName, buildingCode, floorCode, shape, bounds
    }

    /// Whether the plan draws it, which is what lets the app point at it.
    var placed: Bool { shape.count >= 3 }
}

/// One kind of space in the catalogue: `RESTROOM`, "Baño", `FACILITIES`.
struct SpaceType: Decodable, Equatable {
    let code: String
    let name: String
    let category: String?

    init(_ code: String, _ name: String, _ category: String? = nil) {
        self.code = code
        self.name = name
        self.category = category
    }
}

/// A search result written for a person: the building and the floor by name, never by code.
struct SearchResult: Equatable, Identifiable {
    /// What the map is asked for the room with. Not for display.
    let code: String
    let buildingCode: String
    let floorCode: String
    let name: String?
    let doorCode: String?
    let typeCode: String
    let typeName: String?
    let buildingName: String
    let floorName: String
    /// Whether the plan draws it. When not, the result says its exact place is not known yet.
    let placed: Bool

    var id: String { "\(buildingCode)/\(code)" }

    var target: SpaceTarget { SpaceTarget(buildingCode: buildingCode, floorCode: floorCode, code: code) }

    /// The door code, else the name: what the plan's label would say.
    var title: String { doorCode ?? name ?? typeName ?? "Espacio" }
}

enum SearchOutcome: Equatable {
    /// `total` counts every page, so "12 de 40" can be said.
    case found(results: [SearchResult], page: Int, total: Int, hasMore: Bool)
    case offline
    case failed
}

/// Searches the campus: the spaces the map matches, each named with its building and floor. The
/// buildings are read when the first results arrive, and again if that read failed; a result whose
/// building cannot be named says the code the buildings list shows, never the internal one.
@MainActor
final class CampusSearch {
    static let pageSize = 20
    /// The contract's `minLength` for `q`.
    static let minQuery = 2
    /// The contract's `maxLength` for `q`.
    static let maxQuery = 100

    private let map: MapService
    private var buildings: [String: Building]?

    init(map: MapService) { self.map = map }

    /// What a person typed, ready to ask with: surrounding and repeated spaces dropped. Nil when it
    /// is too short to ask: the API would answer `400`.
    nonisolated static func normalise(_ typed: String) -> String? {
        let words = typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        // The contract takes at most 100 characters: a longer text is cut, never sent whole.
        let cut = String(words.prefix(maxQuery)).trimmingCharacters(in: .whitespaces)
        return cut.count >= minQuery ? cut : nil
    }

    /// Page `page` (from 0) of what `query` and/or `type` match. A `query` must already be at least
    /// `minQuery` characters; without one, `type` lists every space of that type.
    func search(query: String?, type: String?, page: Int = 0) async throws -> SearchOutcome {
        do {
            let answer = try await map.searchSpaces(query: query, type: type, page: page, size: Self.pageSize)
            let known = await knownBuildings()
            return .found(
                results: answer.content.map { result($0, known) }, page: answer.page,
                total: answer.totalElements, hasMore: !answer.last
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch APIError.offline {
            return .offline
        } catch {
            if (error as? URLError)?.code == .cancelled { throw CancellationError() }
            return .failed
        }
    }

    /// The catalogue, or nil when it cannot be read: the screen then has no shortcuts, and still searches.
    func types() async -> [SpaceType]? { try? await map.spaceTypes() }

    private func knownBuildings() async -> [String: Building] {
        if let buildings { return buildings }
        guard let read = try? await map.buildings() else { return [:] }
        let byCode = Dictionary(read.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })
        buildings = byCode
        return byCode
    }

    private func result(_ hit: SpaceHit, _ known: [String: Building]) -> SearchResult {
        let building = known[hit.buildingCode]
        func clean(_ text: String?) -> String? { text.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
        return SearchResult(
            code: hit.code, buildingCode: hit.buildingCode, floorCode: hit.floorCode, name: clean(hit.name),
            doorCode: clean(hit.doorCode), typeCode: hit.typeCode, typeName: clean(hit.typeName),
            buildingName: building?.name ?? hit.buildingCode,
            floorName: building?.floors.first { $0.code == hit.floorCode }?.name ?? hit.floorCode,
            placed: hit.placed
        )
    }
}
