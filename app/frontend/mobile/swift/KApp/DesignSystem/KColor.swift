import SwiftUI

/// The colours of the K and the role each one plays.
///
/// The seven brand colours are the ones in `docs/K-COLORS.md`; the greys and tints are the ones
/// `docs/design/mobile/Tokens.dc.html` derives from them. The names match
/// `ui/theme/Color.kt` in the Android client, so the two can be read side by side.
enum KColor {

    /// A colour that has a light and a dark value, chosen by the appearance of the screen it is drawn on.
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// Pink, as text, an icon or a line: links, the arrows, the active tab. Lighter in dark so that it
    /// still reads on the dark surface (4.5:1).
    static let action = dynamic(light: 0xD51A65, dark: 0xFF5C9A)
    /// Pink as the fill of a button, which carries white text in both appearances.
    static let actionFill = Color(hex: 0xD51A65)
    static let onAction = Color.white

    /// Pink over blue. The brand: the login band and the band on every screen behind the bar. It is
    /// the same in both appearances: a purple band is dark enough on either.
    static let brand = Color(hex: 0x522567)
    /// The brand purple as text, an icon or a line over a surface: lightened in dark.
    static let brandText = dynamic(light: 0x522567, dark: 0xC9A6DD)
    /// The fill of what is selected (a view, a day): the brand purple, with white text on it.
    static let selectedFill = dynamic(light: 0x522567, dark: 0x6B3A85)

    /// Green. A course currently being taken. Never put white on it - 1.5:1.
    static let inProgress = Color(hex: 0xC9D329)

    /// Blue. A course, on the rail of its card.
    static let subject = Color(hex: 0x539392)

    /// Green over blue. A course already passed.
    static let passed = Color(hex: 0x3E823E)

    /// Pink over green. Errors, and a failed course. Lighter in dark, where it is drawn as text.
    static let error = dynamic(light: 0xB62325, dark: 0xFF7B7D)

    /// All three at once. The person: the profile shortcut and the profile tab.
    static let person = dynamic(light: 0x592E2A, dark: 0xD9A39B)

    /// The tile behind the crest. White in both appearances, as on Android: the crest's purple parts
    /// are lost on a dark tile.
    static let crestTile = Color.white

    static let background = dynamic(light: 0xF7F4F8, dark: 0x141018)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x1F1A26)
    static let text = dynamic(light: 0x1C1420, dark: 0xF3EEF5)
    static let textSoft = dynamic(light: 0x6B6472, dark: 0xB4ABBA)
    static let border = dynamic(light: 0xE7E2EA, dark: 0x3A3342)

    /// A line too quiet to be a border: the edge of the floating bar, the paler skeleton bars.
    static let borderSoft = dynamic(light: 0xEFEBF1, dark: 0x2B2533)

    /// The floating bar's translucent fill, the hairline inside it and the colour of its shadow (`--glass` and `--line`
    /// in `Inicio-en-vivo.html`).
    static let glass = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x2F / 255, green: 0x27 / 255, blue: 0x34 / 255, alpha: 0xEC / 255)
        : UIColor(white: 1, alpha: 0xE0 / 255) })
    static let glassLine = dynamic(light: 0xE3DCE7, dark: 0x3A323F)
    static let barShadow = Color(hex: 0x1B0626)

    /// A course not taken yet. Same value as `border`; the two roles are named apart on purpose.
    static let pending = dynamic(light: 0xE7E2EA, dark: 0x3A3342)

    /// Hint text inside an empty field, and quiet secondary text. Darker than before in light: the
    /// old value was 2.7:1 on white, below the 4.5:1 text needs.
    static let placeholder = dynamic(light: 0x706879, dark: 0x8B8294)

    /// White at 74%, for text sitting on the purple band.
    static let onBrandSoft = Color.white.opacity(0.74)

    /// The grey of an inactive tab icon.
    static let iconIdle = dynamic(light: 0x8E8794, dark: 0x9A93A0)
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    /// `Color(hex: 0xD51A65)`, so the hexes in the design documents can be pasted as they are.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    /// A colour the server sent, such as `ClassOccurrence.color` or `PensumArea.color`.
    ///
    /// The client does not choose a course's colour: it paints the one it was given. A string that
    /// cannot be read falls back to the subject blue rather than failing, because a class with the
    /// wrong rail is better than a list that does not draw.
    init(apiHex: String?) {
        guard let value = Color.hexValue(apiHex) else {
            self = KColor.subject
            return
        }
        self.init(hex: value)
    }

    /// The ink that reads on a colour the server sent: the dark one on light fills (never white on lime), white on the rest.
    static func ink(onApiHex hex: String?) -> Color {
        inkIsDark(onApiHex: hex) ? Color(hex: 0x1C1420) : .white
    }

    /// Whether the dark ink contrasts more than white does, by WCAG's relative luminance.
    static func inkIsDark(onApiHex hex: String?) -> Bool {
        guard let value = Color.hexValue(hex) else { return false }
        func channel(_ shift: UInt32) -> Double {
            let c = Double((value >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        // The dark ink's own luminance is about 0.008.
        return (luminance + 0.05) / 0.058 > 1.05 / (luminance + 0.05)
    }

    /// `"#539392"` to `0x539392`, or nil when the string is not a six-digit hex colour.
    static func hexValue(_ string: String?) -> UInt32? {
        let cleaned = (string ?? "")
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6 else { return nil }
        return UInt32(cleaned, radix: 16)
    }
}
