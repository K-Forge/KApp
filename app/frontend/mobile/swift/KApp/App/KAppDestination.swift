import SwiftUI

/// The five screens behind the floating bar.
///
/// Declared in the order the bar draws them, left to right: Inicio in the middle, not at the left
/// edge. Mirrors `ui/navigation/KAppDestination.kt` in the Android client, the reference for
/// behaviour.
///
/// `colour` is the colour of the K each destination answers to. It is what tells the four apart on
/// the shortcut tiles, where the icon is the only other difference. Pink is absent on purpose: the
/// active tab is the one thing in the bar that is pink.
enum KAppDestination: String, CaseIterable, Identifiable {
    case profile, semaphore, home, map, schedule

    var id: String { rawValue }

    var title: String {
        switch self {
        case .profile: "Perfil"
        case .semaphore: "Semáforo"
        case .home: "Inicio"
        case .map: "Mapa"
        case .schedule: "Horario"
        }
    }

    /// The tab's icon: the app's own line drawings, the ones of `Inicio-en-vivo.html`, except Semáforo, which is a
    /// traffic light and not the four squares drawn there. The active tab is told apart by its pill and its name.
    var imageName: String {
        switch self {
        case .profile: "PerfilTab"
        case .semaphore: "SemaforoTab"
        case .home: "InicioTab"
        case .map: "MapaTab"
        case .schedule: "HorarioTab"
        }
    }

    var icon: Image { Image(imageName) }

    var colour: Color {
        switch self {
        case .profile: KColor.person
        case .semaphore: KColor.passed
        case .home, .map: KColor.brand
        case .schedule: KColor.subject
        }
    }
}
