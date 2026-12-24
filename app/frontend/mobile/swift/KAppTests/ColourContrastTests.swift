import SwiftUI
import UIKit
import XCTest
@testable import KApp

/// Every text colour against the surface it is drawn on, in both appearances (WCAG: 4.5:1 for text, 3:1 for icons and lines).
final class ColourContrastTests: XCTestCase {

    private func resolve(_ colour: Color, _ style: UIUserInterfaceStyle) -> UIColor {
        UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

    private func luminance(_ colour: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        colour.getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ v: CGFloat) -> Double { v <= 0.03928 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    private func ratio(_ a: Color, _ b: Color, _ style: UIUserInterfaceStyle) -> Double {
        let la = luminance(resolve(a, style)), lb = luminance(resolve(b, style))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private let appearances: [(String, UIUserInterfaceStyle)] = [("light", .light), ("dark", .dark)]

    func testTextReadsOnTheBackgroundAndOnACardInBothAppearances() {
        let text: [(String, Color)] = [
            ("text", KColor.text), ("textSoft", KColor.textSoft), ("placeholder", KColor.placeholder),
            ("brandText", KColor.brandText), ("action", KColor.action), ("error", KColor.error),
        ]
        for (appearance, style) in appearances {
            for (name, colour) in text {
                for (surfaceName, surface) in [("background", KColor.background), ("surface", KColor.surface)] {
                    XCTAssertGreaterThanOrEqual(
                        ratio(colour, surface, style), 4.5, "\(name) on \(surfaceName), \(appearance)"
                    )
                }
            }
        }
    }

    func testWhiteTextOnItsFillsReadsInBothAppearances() {
        for (appearance, style) in appearances {
            XCTAssertGreaterThanOrEqual(ratio(Color.white, KColor.actionFill, style), 4.5, "button, \(appearance)")
            XCTAssertGreaterThanOrEqual(ratio(Color.white, KColor.selectedFill, style), 4.5, "selected, \(appearance)")
            XCTAssertGreaterThanOrEqual(ratio(Color.white, KColor.brand, style), 4.5, "band, \(appearance)")
        }
    }

    func testIconsAndLinesAreSeenInBothAppearances() {
        for (appearance, style) in appearances {
            XCTAssertGreaterThanOrEqual(ratio(KColor.iconIdle, KColor.surface, style), 3, "idle tab icon, \(appearance)")
            XCTAssertGreaterThanOrEqual(ratio(KColor.subject, KColor.surface, style), 3, "subject rail, \(appearance)")
            XCTAssertGreaterThanOrEqual(ratio(KColor.passed, KColor.surface, style), 3, "passed, \(appearance)")
            XCTAssertGreaterThanOrEqual(ratio(KColor.border, KColor.background, style), 1.15, "card edge, \(appearance)")
        }
    }

    func testTheAppearancesReallyDiffer() {
        XCTAssertNotEqual(resolve(KColor.background, .light), resolve(KColor.background, .dark))
        XCTAssertNotEqual(resolve(KColor.text, .light), resolve(KColor.text, .dark))
    }

    /// `colour` at `opacity` over `surface`, as a message or a label draws its tint.
    private func tinted(_ colour: Color, _ opacity: Double, over surface: Color, _ style: UIUserInterfaceStyle) -> Color {
        func parts(_ c: Color) -> (CGFloat, CGFloat, CGFloat) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            resolve(c, style).getRed(&r, green: &g, blue: &b, alpha: &a)
            return (r, g, b)
        }
        let (cr, cg, cb) = parts(colour), (sr, sg, sb) = parts(surface), o = CGFloat(opacity)
        return Color(.sRGB, red: Double(cr * o + sr * (1 - o)), green: Double(cg * o + sg * (1 - o)), blue: Double(cb * o + sb * (1 - o)))
    }

    /// Where the tints really are drawn: the icon of a message on its own 8% tint, and the role label of Perfil as text on its 10% tint.
    func testMessagesAndLabelsReadOnTheirOwnTint() {
        for (appearance, style) in appearances {
            for (name, icon) in [("success", KColor.passed), ("error", KColor.error), ("info", KColor.brandText)] {
                let tint = tinted(icon, 0.08, over: KColor.surface, style)
                XCTAssertGreaterThanOrEqual(ratio(icon, tint, style), 3, "\(name) icon on its tint, \(appearance)")
                XCTAssertGreaterThanOrEqual(ratio(KColor.text, tint, style), 4.5, "message text on \(name) tint, \(appearance)")
            }
            for (name, label) in [("brandText", KColor.brandText), ("error", KColor.error)] {
                let tint = tinted(label, 0.10, over: KColor.surface, style)
                XCTAssertGreaterThanOrEqual(ratio(label, tint, style), 4.5, "role label \(name) on its tint, \(appearance)")
            }
        }
    }
}
