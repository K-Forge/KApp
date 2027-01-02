import SwiftUI

/// What the three things on Inicio's top open (#496): the K, the bell and the avatar.
enum TopSheet: String, Identifiable {
    case now, alerts, account
    var id: String { rawValue }
}

/// The K's sheet: what is happening now, said in full, and the way to the class when there is one.
struct NowSheet: View {
    let text: NowText
    var hasRoute = false
    /// Nil for a role with no map.
    var onDirections: ((ClassOccurrence) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(text.headline)
                    .font(KFont.text(.title, weight: .bold))
                    .foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                if let subject = text.subject {
                    Text(subject).font(KType.subject).foregroundStyle(KColor.text)
                }
                if !text.facts.isEmpty { NowFacts(facts: text.facts) }
                if text.time == nil, let place = text.place {
                    Text(place).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                if let after = text.after {
                    Text(after).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                if text.goes, let target = text.target, let onDirections {
                    PrimaryButton(title: NowBlock.directionsTitle(hasRoute: hasRoute), systemImage: "location.fill", height: 54, radius: 27) { onDirections(target) }
                        .padding(.top, 8)
                }
                // With an event already said above, this section would contradict it.
                if !text.hasEvent {
                    Text("Ahora en la universidad")
                        .font(KType.section).foregroundStyle(KColor.text)
                        .padding(.top, 14)
                    // Nothing reads events yet, and the sheet does not pretend otherwise.
                    Text("Todavía no leemos los eventos de la universidad en esta app.")
                        .font(KType.body).foregroundStyle(KColor.textSoft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }
}

/// The bell's sheet. There are no notices on this phone yet, and it says so instead of drawing examples.
struct AlertsSheet: View {
    static let message = "Todavía no recibes avisos en esta app. Cuando los haya, los verás aquí."

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Avisos").font(KFont.text(.title, weight: .bold)).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                Text(Self.message).font(KType.body).foregroundStyle(KColor.textSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
    }
}

/// The avatar's sheet: who is signed in, their profile and the way out. What is done at the university is on Inicio, once.
struct AccountSheet: View {
    let name: String
    let detail: String?
    var onProfile: () -> Void
    var onSignOut: () -> Void
    @State private var confirmingSignOut = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(name).font(KFont.text(.title2, weight: .bold)).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                if let detail { Text(detail).font(KType.body).foregroundStyle(KColor.textSoft) }
                VStack(spacing: 0) {
                    InicioRow(icon: "person", title: "Mi perfil", subtitle: "Foto y datos de tu cuenta", action: onProfile)
                    InicioRow(icon: "rectangle.portrait.and.arrow.right", title: "Cerrar sesión") { confirmingSignOut = true }
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .signOutConfirmation(isPresented: $confirmingSignOut, onSignOut: onSignOut)
    }
}

/// The bell of Inicio's top: a button with no badge, because nothing counts notices yet.
struct BellButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "bell")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(KColor.text)
                .frame(width: 48, height: 48)
                .background(KColor.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Avisos")
    }
}
