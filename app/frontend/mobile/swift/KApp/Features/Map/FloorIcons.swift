import UIKit

/// The SF Symbol each type draws, from `typeIcons` in the shared style. The style names the
/// symbol, not the type's code in this app, so a new type that reuses an icon needs no code. A type
/// with no entry, or whose symbol this iOS does not have, draws no icon: never a broken one.
enum FloorIcons {

    static func symbol(for typeCode: String, in style: MapStyle) -> String? {
        guard let name = style.typeIcons[typeCode]?.sfSymbol, UIImage(systemName: name) != nil else { return nil }
        return name
    }

    /// Each type in `style` that has an icon this iOS can draw, with its symbol.
    static func forTypes(_ style: MapStyle) -> [String: String] {
        style.typeIcons.keys.reduce(into: [:]) { icons, type in icons[type] = symbol(for: type, in: style) }
    }
}
