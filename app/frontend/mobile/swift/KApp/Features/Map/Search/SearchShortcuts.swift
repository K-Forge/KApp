import Foundation

/// A shortcut over the search: one space type, by the name the API gives it, with the symbol the map draws it with.
struct SearchShortcut: Equatable, Identifiable {
    let typeCode: String
    let name: String
    let symbol: String

    var id: String { typeCode }
}

enum SearchShortcuts {
    /// The categories people look for in passing, in the order they come first: the API's own closed list.
    private static let onTheWay = ["FACILITIES", "SOCIAL", "PUBLIC_SERVICE"]

    /// The types people go looking for, out of the API's own catalogue: those the shared map style
    /// gives an icon, without the stairs, lifts and entrances of `CIRCULATION`, which are somewhere
    /// to pass through. What is needed on the way comes before where class is, each category keeping
    /// the catalogue's order. Nothing here names a place: a type the portal adds and the style draws
    /// joins with no release. `symbol` says which of the style's symbols this iOS can draw.
    static func of(_ types: [SpaceType], style: MapStyle, symbol: (String, MapStyle) -> String? = FloorIcons.symbol) -> [SearchShortcut] {
        let ranked = types.enumerated().filter { $0.element.category != "CIRCULATION" }.sorted {
            let (a, b) = (rank($0.element.category), rank($1.element.category))
            return a == b ? $0.offset < $1.offset : a < b
        }
        return ranked.compactMap { _, type in
            symbol(type.code, style).map { SearchShortcut(typeCode: type.code, name: type.name, symbol: $0) }
        }
    }

    private static func rank(_ category: String?) -> Int {
        category.flatMap { onTheWay.firstIndex(of: $0) } ?? onTheWay.count
    }
}
