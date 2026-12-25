import Foundation

/// `docs/design/map-style.json`, the style every KApp client draws a floor with. The app keeps a
/// copy next to this file, as a resource; `MapStyleTests` fails when the two drift apart. Colours
/// stay `#RRGGBB` strings here, so the style is tested without a screen.
struct MapStyle: Decodable, Equatable {
    let version: Int
    let layers: [String]
    let floor: Themed<FloorColors>
    let outline: MapStroke
    let spaces: SpacesStyle
    let categories: [String: Themed<String>]
    let fallbackCategory: String
    let typeIcons: [String: TypeIcon]
    let icons: IconsStyle
    let labels: LabelsStyle
    let doors: MapStroke
    let corridors: MapStroke
    let selection: SelectionStyle

    /// The fill of a space of `category`: an unknown or missing one is `fallbackCategory`.
    func categoryColor(_ category: String?, dark: Bool) -> String {
        let themed = category.flatMap { categories[$0] } ?? categories[fallbackCategory]
        return themed?.pick(dark: dark) ?? "#FFD9D4"
    }

    /// Where a space's label stands in `labels.priority`: lower wins a collision. A type with an
    /// icon ranks as `typeIcons`; any other space by its category.
    func labelRank(_ space: FloorSpace) -> Int {
        let key: String
        if typeIcons[space.typeCode] != nil {
            key = "typeIcons"
        } else if let category = space.category, categories[category] != nil {
            key = category
        } else {
            key = fallbackCategory
        }
        return labels.priority.firstIndex(of: key) ?? labels.priority.count
    }

    /// Where the app's copy of the style is, in its bundle.
    static let bundledURL = Bundle(for: BundleToken.self).url(forResource: "map-style", withExtension: "json")!

    /// The style the app ships. The file is part of the app and `MapStyleTests` reads it: a failure
    /// here is a build mistake.
    static let bundled: MapStyle = try! decode(Data(contentsOf: bundledURL))

    static func decode(_ data: Data) throws -> MapStyle {
        try JSONDecoder().decode(MapStyle.self, from: data)
    }

    private final class BundleToken {}
}

/// A value with a light and a dark version. Clients follow the system theme.
struct Themed<Value: Decodable & Equatable>: Decodable, Equatable {
    let light: Value
    let dark: Value

    func pick(dark isDark: Bool) -> Value { isDark ? dark : light }
}

struct FloorColors: Decodable, Equatable {
    let fill: String
    let background: String
}

struct MapStrokeColor: Decodable, Equatable {
    let stroke: String
}

struct MapStroke: Decodable, Equatable {
    let light: MapStrokeColor
    let dark: MapStrokeColor
    let widthDp: Double

    func color(dark isDark: Bool) -> String { (isDark ? dark : light).stroke }
}

struct SpacesStyle: Decodable, Equatable {
    let light: MapStrokeColor
    let dark: MapStrokeColor
    let strokeWidthDp: Double

    func stroke(dark isDark: Bool) -> String { (isDark ? dark : light).stroke }
}

struct TypeIcon: Decodable, Equatable {
    let material: String
    let sfSymbol: String
}

struct IconColors: Decodable, Equatable {
    let fill: String
    let glyph: String
}

/// The round mark a typed space carries: `sizeDp` across, a `glyph` on a `fill`.
struct IconsStyle: Decodable, Equatable {
    let sizeDp: Double
    let light: IconColors
    let dark: IconColors

    func colors(dark isDark: Bool) -> IconColors { isDark ? dark : light }
}

struct LabelColors: Decodable, Equatable {
    let color: String
    let halo: String
}

struct LabelsStyle: Decodable, Equatable {
    let light: LabelColors
    let dark: LabelColors
    let minSizeSp: Double
    let maxSizeSp: Double
    let hideWhenWiderThanSpace: Bool
    let priority: [String]

    func colors(dark isDark: Bool) -> LabelColors { isDark ? dark : light }
}

struct SelectionColors: Decodable, Equatable {
    let stroke: String
    let fillAlpha: Double
}

struct SelectionStyle: Decodable, Equatable {
    let light: SelectionColors
    let dark: SelectionColors
    let widthDp: Double

    func colors(dark isDark: Bool) -> SelectionColors { isDark ? dark : light }
}

/// `#RRGGBB` as a number, or nil when it is not one.
func rgb(of hex: String) -> UInt32? {
    guard hex.hasPrefix("#"), hex.count == 7 else { return nil }
    return UInt32(hex.dropFirst(), radix: 16)
}
