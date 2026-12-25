import Foundation

/// A box colour and the colour of the text on it, as `0xRRGGBB`. The canvas turns them into a
/// `Color` where it draws; they stay numbers here so the contrast can be tested without a screen.
struct SemesterColour: Equatable {
    let fill: UInt32
    let onFill: UInt32
}

/// The colour of each semester on the semáforo canvas (#311), the same as the Android client's:
/// ten that repeat after the tenth, and a neutral one for a course whose semester is not known.
/// Pink is not among them, since it means "you can touch this". Every pair has 4.5:1 or more
/// between its text and its fill, in the light and in the dark set, and `SemesterColorsTests`
/// checks it. The colour is never the only thing that says the semester: the card prints it too.
enum SemesterColors {
    private static let light: [SemesterColour] = [
        (0x2F72A6, 0xFFFFFF), (0x5B5B63, 0xFFFFFF), (0xF2E9D8, 0x1C1420),
        (0x237A68, 0xFFFFFF), (0x8A4FB0, 0xFFFFFF), (0x5A2FC2, 0xFFFFFF),
        (0xE08A2E, 0x1C1420), (0xC9D329, 0x1C1420), (0x8CC4EE, 0x1C1420),
        (0xC9A6F2, 0x1C1420),
    ].map { SemesterColour(fill: $0.0, onFill: $0.1) }

    private static let dark: [SemesterColour] = [
        (0x5B9BD5, 0x0F1A24), (0x9A9AA6, 0x14141A), (0xD9CFBA, 0x1C1420),
        (0x4FB89F, 0x0B1F1A), (0xB98AD9, 0x1C1126), (0x9B82EE, 0x120A2A),
        (0xE8A24F, 0x1C1420), (0xC9D329, 0x1C1420), (0x8CC4EE, 0x0F1A24),
        (0xC9A6F2, 0x1C1126),
    ].map { SemesterColour(fill: $0.0, onFill: $0.1) }

    static let neutralLight = SemesterColour(fill: 0xE7E2EA, onFill: 0x1C1420)
    static let neutralDark = SemesterColour(fill: 0x3A3340, onFill: 0xF1EBF4)

    /// How many distinct colours there are before they repeat.
    static var size: Int { light.count }

    /// The colour of `semester` (1 is the first); nil, or less than 1, is the neutral one.
    static func of(_ semester: Int?, dark isDark: Bool) -> SemesterColour {
        guard let semester, semester >= 1 else { return isDark ? neutralDark : neutralLight }
        let set = isDark ? dark : light
        return set[(semester - 1) % set.count]
    }

    /// Every pair, for the tests.
    static func all(dark isDark: Bool) -> [SemesterColour] {
        (isDark ? dark : light) + [isDark ? neutralDark : neutralLight]
    }
}

/// WCAG contrast ratio between two `0xRRGGBB` colours, 1 to 21.
func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    func luminance(_ rgb: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let v = Double((rgb >> shift) & 0xFF) / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
    let hi = max(luminance(a), luminance(b))
    let lo = min(luminance(a), luminance(b))
    return (hi + 0.05) / (lo + 0.05)
}

/// A semester as a Roman numeral, as the pensum prints it; beyond the twentieth, the number.
func romanSemester(_ n: Int) -> String {
    guard (1...20).contains(n) else { return String(n) }
    var rest = n
    var text = ""
    for (value, symbol) in [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
        while rest >= value { text += symbol; rest -= value }
    }
    return text
}
