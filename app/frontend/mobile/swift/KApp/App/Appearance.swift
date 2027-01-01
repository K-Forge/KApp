import SwiftUI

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

    /// Nil follows the phone.
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
