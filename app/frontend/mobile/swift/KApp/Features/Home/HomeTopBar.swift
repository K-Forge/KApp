import SwiftUI

/// What the three things on Inicio's top open (#496): the K, the bell and the avatar.
enum TopSheet: String, Identifiable {
    case now, alerts, account
    var id: String { rawValue }
}

/// The K's sheet: what is happening now, said in full, and the way to the class when there is one.
struct NowSheet: View {
    let text: NowText
    var onOpenClass: (ClassOccurrence) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(text.headline)
                    .font(.system(.title, weight: .bold))
                    .foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                if let subject = text.subject {
                    Text(subject).font(KType.subject).foregroundStyle(KColor.text)
                }
                if let place = text.place {
                    Text(place).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                if let after = text.after {
                    Text(after).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                if let target = text.target {
                    PrimaryButton(title: "Ver la clase y cómo llegar", systemImage: "location.fill") { onOpenClass(target) }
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
                Text("Avisos").font(.system(.title, weight: .bold)).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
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
                Text(name).font(.system(.title2, weight: .bold)).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
                if let detail { Text(detail).font(KType.body).foregroundStyle(KColor.textSoft) }
                VStack(spacing: 8) {
                    row("person", "Mi perfil", "Foto y datos de tu cuenta", onProfile)
                }
                .padding(.top, 8)
                SecondaryButton(title: "Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right") {
                    confirmingSignOut = true
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .signOutConfirmation(isPresented: $confirmingSignOut, onSignOut: onSignOut)
    }

    private func row(_ icon: String, _ title: String, _ subtitle: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18)).foregroundStyle(KColor.brandText)
                    .frame(width: 40, height: 40).background(KColor.brandText.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(KType.rowTitle).foregroundStyle(KColor.text)
                    Text(subtitle).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(KType.label).foregroundStyle(KColor.textSoft).accessibilityHidden(true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .kCard(elevated: false)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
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
