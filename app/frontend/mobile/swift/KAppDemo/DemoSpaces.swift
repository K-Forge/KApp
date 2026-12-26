import Foundation

/// The map's search, answered by the demo with the floors it already carries: the same spaces the
/// floors draw, found by the rule the API documents (whole words of the door code, name and
/// aliases, ignoring case and accents) and not a result invented for the occasion. It is an
/// approximation of the server's relevance, which the demo has no way to run. The Swift twin of
/// Android's `DemoSpaces`, and it is held to the same cases.
///
/// The same floors give the catalogue of types and any room's detail, so every result opens.
struct DemoSpaces: Sendable {
    typealias JSON = [String: Any]

    private struct Floor {
        let building: String
        let buildingName: String
        let campus: String?
        let wings: [Any]
        let code: String
        let name: String
        let level: Double
    }

    private struct Entry {
        let floor: Floor
        let space: JSON
        let words: Set<String>
        let door: String?
        var code: String { space["code"] as? String ?? "" }
        var typeCode: String? { space["typeCode"] as? String }
    }

    private nonisolated(unsafe) let entries: [Entry]

    init(files: DemoFiles) {
        var all: [Entry] = []
        for building in files.list("get/api/map/buildings").sorted() {
            let folder = "get/api/map/buildings/\(building)/floors"
            let floors: [(Floor, [JSON])] = files.list(folder).sorted().filter { $0.hasSuffix(".json") }.compactMap { file in
                guard let data = files.read("\(folder)/\(file)"),
                      let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return nil }
                let floor = Floor(
                    building: json["buildingCode"] as? String ?? building,
                    buildingName: json["buildingName"] as? String ?? "",
                    campus: json["campus"] as? String,
                    wings: json["wings"] as? [Any] ?? [],
                    code: json["code"] as? String ?? "",
                    name: json["name"] as? String ?? "",
                    level: (json["level"] as? NSNumber)?.doubleValue ?? 0
                )
                return (floor, json["spaces"] as? [JSON] ?? [])
            }
            // A stable sort by level keeps the files' own (sorted) order between floors of one level.
            let byLevel = floors.enumerated().sorted {
                ($0.element.0.level, $0.offset) < ($1.element.0.level, $1.offset)
            }.map(\.element)
            for (floor, spaces) in byLevel {
                for space in spaces.sorted(by: { ($0["code"] as? String ?? "") < ($1["code"] as? String ?? "") }) {
                    let door = (space["doorCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    var words = Set<String>()
                    if let door { words.formUnion(Self.wordsOf(door)) }
                    if let name = space["name"] as? String { words.formUnion(Self.wordsOf(name)) }
                    for alias in space["aliases"] as? [String] ?? [] { words.formUnion(Self.wordsOf(alias)) }
                    all.append(Entry(floor: floor, space: space, words: words, door: door))
                }
            }
        }
        entries = all
    }

    /// `GET /api/map/space-types`: the types the floors use, by category and then name, as the API orders them.
    func types() -> Data {
        struct Type: Hashable { let code: String; let name: String; let category: String }
        var seen = Set<Type>()
        var kinds: [Type] = []
        for entry in entries {
            guard let code = entry.typeCode else { continue }
            let type = Type(
                code: code,
                name: entry.space["typeName"] as? String ?? code,
                category: entry.space["category"] as? String ?? "OTHER"
            )
            if seen.insert(type).inserted { kinds.append(type) }
        }
        let rank = { (category: String) in Self.categoryOrder.firstIndex(of: category) ?? Self.categoryOrder.count }
        let sorted = kinds.enumerated().sorted {
            (rank($0.element.category), $0.element.name, $0.offset) < (rank($1.element.category), $1.element.name, $1.offset)
        }.map(\.element)
        return Self.encode(sorted.map { ["code": $0.code, "name": $0.name, "category": $0.category] as JSON })
    }

    /// `GET /api/map/spaces/search`. A `query` matches a space when every one of its words is a
    /// whole word of the space's door code, name or aliases; the best matches come first (the door
    /// code itself, then the name's start), the rest by building, floor and code.
    func search(query: String?, type: String?, page: Int, size: Int) -> Data {
        let asked = query.map(Self.wordsOf).flatMap { $0.isEmpty ? nil : $0 }
        var matches = entries
            .filter { type == nil || $0.typeCode == type }
            .filter { asked == nil || $0.words.isSuperset(of: asked!) }
        if let asked {
            matches = matches.enumerated().sorted { (rank($0.element, asked), $0.offset) < (rank($1.element, asked), $1.offset) }
                .map(\.element)
        }
        let pageSize = min(max(size, 1), 100)
        let from = min(max(page, 0) * pageSize, matches.count)
        let to = min(from + pageSize, matches.count)
        return Self.encode([
            "content": matches[from..<to].map(\.space),
            "page": max(page, 0),
            "size": pageSize,
            "totalElements": matches.count,
            "totalPages": (matches.count + pageSize - 1) / pageSize,
            "first": page <= 0,
            "last": to >= matches.count,
        ] as JSON)
    }

    /// `GET /api/map/spaces/{code}?buildingCode=`: the room with its floor and building, built from
    /// the floor that has it, or nil when no floor does.
    func detail(buildingCode: String?, code: String) -> Data? {
        guard let entry = entries.first(where: { $0.floor.building == buildingCode && $0.code == code }) else { return nil }
        let floor = entry.floor
        var building: JSON = ["code": floor.building, "name": floor.buildingName, "wings": floor.wings]
        if let campus = floor.campus { building["campus"] = campus }
        var room = entry.space
        room["floor"] = ["code": floor.code, "name": floor.name, "level": floor.level] as JSON
        room["building"] = building
        return Self.encode(room)
    }

    /// Lower is better: the door code itself, then a name that starts with the query, then the rest.
    private func rank(_ entry: Entry, _ asked: [String]) -> Int {
        if let door = entry.door, Self.wordsOf(door) == asked { return 0 }
        if let name = entry.space["name"] as? String, Array(Self.wordsOf(name).prefix(asked.count)) == asked { return 1 }
        return 2
    }

    private static let categoryOrder = ["TEACHING", "PUBLIC_SERVICE", "OFFICE", "SOCIAL", "FACILITIES", "CIRCULATION", "OTHER"]

    /// The words of `text`, lower case and without accents: what "whole words" is judged on.
    static func wordsOf(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func encode(_ value: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data()
    }
}
