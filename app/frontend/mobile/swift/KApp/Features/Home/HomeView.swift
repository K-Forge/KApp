import SwiftUI

/// Inicio (#315): the greeting, the next class and the whole day, from the timetable alone.
///
/// The four shortcuts that repeated the tab bar are gone. The time on screen follows the clock
/// while the screen is open. An account with no profile role is told why it sees so little.
struct HomeView: View {
    let workspace: Workspace

    private var greeting: Greeting {
        if case .loaded(let profile) = workspace.profile { return Greeting(profile) }
        return .unknown
    }

    var body: some View {
        BandScreen(
            title: greeting.title,
            onRefresh: {
                async let profile: Void = workspace.reloadProfile()
                async let day: Void = workspace.home.load()
                _ = await (profile, day)
            },
            trailing: { avatar }
        ) {
            if workspace.session.profileRole == .unassigned {
                NoRoleCard()
            } else if workspace.destinations.contains(.schedule) {
                TimelineView(.everyMinute) { context in
                    DayView(
                        model: workspace.home,
                        now: context.date,
                        onOpenClass: { workspace.schedule.open($0) },
                        onOpenDay: { date in
                            Task {
                                await workspace.schedule.openDay(date)
                                workspace.open(.schedule)
                            }
                        }
                    )
                }
            } else {
                NoticeCard(
                    systemImage: "calendar",
                    title: "Tu cuenta no tiene horario de clases",
                    message: "Lo que necesites de la universidad lo encuentras en las otras pestañas."
                )
            }
        }
        .sheet(item: Binding(
            get: { workspace.schedule.openClass },
            set: { if $0 == nil { workspace.schedule.close() } }
        )) { occurrence in
            ClassSheet(model: workspace.schedule, occurrence: occurrence, onDirections: { workspace.showOnMap($0) })
                .presentationDetents([.medium, .large])
        }
    }

    private var avatar: some View {
        Button { workspace.open(.profile) } label: {
            Group {
                if greeting.initials.isEmpty {
                    Image(systemName: "person.fill").font(KType.body)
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
}

/// What an account with `ROLE_UNASSIGNED` reads on Inicio, word for word as on Android.
struct NoRoleCard: View {
    static let message = "Tu cuenta aún no tiene un rol asignado. Comunícate con TI."

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "person")
                .font(.system(size: 22))
                .foregroundStyle(KColor.brandText)
                .frame(width: 48, height: 48)
                .background(KColor.brandText.opacity(0.16))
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
