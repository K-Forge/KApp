import Foundation

/// A floor as a list, for VoiceOver and large text, where the drawing cannot be read: every space of
/// the floor, drawn or not, with its name, its type and whether it is on the plan. Built from the
/// floor's own data; it names no building, floor or room.
enum FloorListing {

    struct Row: Equatable, Identifiable {
        /// The space's `code`: for telling rows apart, never shown.
        let id: String
        /// `doorCode`, else `name`: the same text the plan's label would carry.
        let title: String
        /// The type as the API names it ("Aula"), when it does.
        let kind: String?
        /// Whether the space has a shape on the plan. One that is not drawn says so, and says nothing more.
        let drawn: Bool
        /// The name next to the door number when they differ, so a room is found by either.
        let name: String?
    }

    struct Section: Equatable, Identifiable {
        let id: String
        let title: String
        let rows: [Row]
        /// The spaces nobody has identified yet: shown apart so they do not bury the rest.
        let unidentified: Bool
    }

    /// The contract's closed list of categories, in the order a person looks for them.
    private static let order = ["TEACHING", "PUBLIC_SERVICE", "OFFICE", "SOCIAL", "FACILITIES", "CIRCULATION", "OTHER"]

    private static let titles = [
        "TEACHING": "Docencia", "PUBLIC_SERVICE": "Atención", "OFFICE": "Oficinas", "SOCIAL": "Bienestar y social",
        "FACILITIES": "Servicios", "CIRCULATION": "Circulación", "OTHER": "Otros espacios",
    ]

    static let unidentifiedTitle = "Sin identificar"

    /// The floor's spaces grouped by category and ordered by what they are called, numbers as numbers
    /// (2 before 10). A `query` keeps the spaces it matches by door code, name, type or alias,
    /// ignoring case and accents. A category this client does not know is "Otros espacios".
    static func sections(_ plan: FloorPlan, query: String = "") -> [Section] {
        let wanted = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let kept = plan.spaces.filter { wanted.isEmpty || matches($0, wanted) }

        var groups: [String: [FloorSpace]] = [:]
        var unidentified: [FloorSpace] = []
        for space in kept {
            if space.category == "OTHER", FloorLabels.text(space) == nil {
                unidentified.append(space)
            } else {
                groups[known(space.category), default: []].append(space)
            }
        }
        var sections = order.compactMap { category -> Section? in
            guard let spaces = groups[category] else { return nil }
            return Section(id: category, title: titles[category] ?? "", rows: rows(spaces), unidentified: false)
        }
        if !unidentified.isEmpty {
            sections.append(Section(id: "UNIDENTIFIED", title: unidentifiedTitle, rows: rows(unidentified), unidentified: true))
        }
        return sections
    }

    private static func known(_ category: String?) -> String {
        category.flatMap { titles[$0] != nil ? $0 : nil } ?? "OTHER"
    }

    private static func rows(_ spaces: [FloorSpace]) -> [Row] {
        spaces.map { space in
            let title = FloorLabels.text(space) ?? space.name
            let name = space.doorCode != nil && !space.name.isEmpty && space.name != title ? space.name : nil
            // A type that only repeats the title or the name ("Recepción / Recepción") is not said twice.
            let kind = space.typeName.flatMap { $0.isEmpty ? nil : $0 }.flatMap { kind in
                [title, name].compactMap { $0 }.contains { fold($0) == fold(kind) } ? nil : kind
            }
            return Row(
                id: space.code, title: title.isEmpty ? unidentifiedTitle : title,
                kind: kind, drawn: space.shape.count >= 3, name: name
            )
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func matches(_ space: FloorSpace, _ wanted: String) -> Bool {
        ([space.doorCode, space.name, space.typeName].compactMap { $0 } + space.aliases)
            .contains { fold($0).contains(wanted) }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
