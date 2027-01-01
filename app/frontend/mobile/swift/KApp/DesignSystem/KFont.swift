import CoreText
import SwiftUI
import UIKit

/// The app's typeface, decided here and nowhere else.
///
/// Outfit, as in the approved mock-up, under the SIL Open Font License (`Fonts/Outfit-OFL.txt`). The four faces are
/// static instances of Google Fonts' variable file, so a weight is a face and never a synthetic bold. Setting `family`
/// to nil puts Apple's typeface back everywhere.
enum KFont {
    static let family: String? = "Outfit"

    static let faces = ["Regular", "Medium", "SemiBold", "Bold"]

    /// A text style at the system's size for it, growing with the person's text size.
    static func text(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        guard let family else { return weight.map { Font.system(style, weight: $0) } ?? Font.system(style) }
        // The system draws a headline semibold; the other styles are regular.
        let face = face(weight ?? (style == .headline ? .semibold : .regular))
        register()
        return .custom("\(family)-\(face)", size: size(of: style), relativeTo: style)
    }

    /// A size that does not grow, for the places whose container has a fixed height.
    static func fixed(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        guard let family else { return .system(size: size, weight: weight) }
        register()
        return .custom("\(family)-\(face(weight))", fixedSize: size)
    }

    /// For measuring text with UIKit what `fixed` draws.
    static func uiFont(size: CGFloat, weight: Font.Weight) -> UIFont {
        register()
        if let family, let font = UIFont(name: "\(family)-\(face(weight))", size: size) { return font }
        return .systemFont(ofSize: size, weight: weight == .semibold ? .semibold : .regular)
    }

    static func face(_ weight: Font.Weight) -> String {
        switch weight {
        case .medium: "Medium"
        case .semibold: "SemiBold"
        case .bold, .heavy, .black: "Bold"
        default: "Regular"
        }
    }

    /// The system's point size for each style at the default text size.
    static func size(of style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    /// Registered at first use rather than in Info.plist, so the app, the demo and the tests share one list.
    private static let registration: Void = {
        for face in faces {
            guard let family, let url = Bundle.main.url(forResource: "\(family)-\(face)", withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    static func register() { _ = registration }
}
