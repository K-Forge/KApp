import SwiftUI
import UIKit

/// Light, dark, or whatever the phone is set to. Kept on this phone and chosen in Perfil.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "kapp.appearance"

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Oscuro"
        }
    }

    var symbol: String {
        switch self {
        case .system: "iphone"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    /// Unspecified follows the phone.
    var style: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    /// Set on the windows, not with `preferredColorScheme`: that one can keep the last forced scheme when it goes back
    /// to nil, above all on a sheet already open.
    @MainActor
    func apply(to windows: [UIWindow]? = nil) {
        let all = windows ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        for window in all { window.overrideUserInterfaceStyle = style }
    }
}
