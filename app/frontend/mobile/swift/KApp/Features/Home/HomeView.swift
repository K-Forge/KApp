import SwiftUI

/// Inicio: the greeting, and a shortcut to each of the other tabs this role sees.
///
/// The day's classes and the semester's progress arrive with the schedule (#133) and semáforo
/// (#131) contracts. An account with no profile role is told why it sees so little.
struct HomeView: View {
    let workspace: Workspace

    private var greeting: Greeting {
        if case .loaded(let profile) = workspace.profile { return Greeting(profile) }
        return .unknown
    }

    private var shortcuts: [KAppDestination] {
        workspace.destinations.filter { $0 != .home }
    }

    var body: some View {
        BandScreen(title: greeting.title, onRefresh: workspace.reloadProfile, trailing: { avatar }) {
            if workspace.session.profileRole == .unassigned {
                NoRoleCard()
            } else if workspace.destinations.contains(.schedule) {
                PendingScreenCard(destination: .home)
            }

            shortcutTiles
                .padding(.top, 18)
        }
    }

    private var avatar: some View {
        Button { workspace.open(.profile) } label: {
            Group {
                if greeting.initials.isEmpty {
                    Image(systemName: "person.fill").font(.system(size: 14))
                } else {
                    Text(greeting.initials).font(.system(size: 13, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Circle().fill(.white.opacity(0.18)))
            .overlay(Circle().stroke(.white.opacity(0.28), lineWidth: 1))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Abrir tu perfil")
    }

    private var shortcutTiles: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(shortcuts) { destination in
                Button { workspace.open(destination) } label: {
                    VStack(spacing: 6) {
                        Image(systemName: destination.symbol)
                            .font(.system(size: 20))
                            .foregroundStyle(destination.colour)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(destination.colour.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: KMetrics.tileRadius, style: .continuous))
                        Text(destination.title)
                            .font(KType.label)
                            .foregroundStyle(KColor.text)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// What an account with `ROLE_UNASSIGNED` reads on Inicio, word for word as on Android.
struct NoRoleCard: View {
    static let message = "Tu cuenta aún no tiene un rol asignado. Comunícate con TI."

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "person")
                .font(.system(size: 22))
                .foregroundStyle(KColor.brand)
                .frame(width: 48, height: 48)
                .background(KColor.brand.opacity(0.16))
                .clipShape(Circle())
                .accessibilityHidden(true)
            Text(Self.message)
                .font(KType.section)
                .foregroundStyle(KColor.text)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 168)
        .kCard(elevated: true)
    }
}
