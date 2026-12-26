import SwiftUI

/// The login, or the signed-in app. Nothing else decides which.
struct RootView: View {
    let app: AppModel
    // Held here rather than built in `body`, which runs again on every change.
    @State private var login: LoginViewModel

    init(app: AppModel) {
        self.app = app
        _login = State(initialValue: LoginViewModel(app: app))
    }

    var body: some View {
        Group {
            if let workspace = app.workspace {
                SignedInView(workspace: workspace, onSignOut: { Task { await app.signOut() } }, onLeavePass: { app.leaveAsVisitor() }, onCheckPass: { app.checkVisitorPass() })
            } else {
                LoginView(app: app, model: login)
            }
        }
        .animation(.default, value: app.workspace == nil)
    }
}

/// The tabs of the signed-in profile role.
private struct SignedInView: View {
    @Bindable var workspace: Workspace
    let onSignOut: () -> Void
    /// A visitor's "Salir".
    let onLeavePass: () -> Void
    /// A visitor's pass may have run out while the app waited.
    let onCheckPass: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            // "Today" is the calendar's, not the day the app was opened.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await workspace.schedule.refreshToday() }
                    onCheckPass()
                }
            }
    }

    private var content: some View {
        MainShell(destinations: workspace.destinations, selection: $workspace.selectedTab) { destination in
            switch destination {
            case .home: HomeView(workspace: workspace)
            case .profile: ProfileView(workspace: workspace, onSignOut: onSignOut)
            case .schedule: ScheduleView(model: workspace.schedule, onDirections: { workspace.showOnMap($0) })
            case .semaphore: SemaphoreView(model: workspace.semaphore)
            case .map: MapView(model: workspace.map, damageReports: workspace.damageReports, passEnd: workspace.passEnd(), onLeavePass: workspace.session.isVisitor ? onLeavePass : nil)
            }
        }
    }
}

/// A signed-in screen with the floating bar over it.
///
/// The bar is drawn after the content and in the same stack, so it sits on top of whatever scrolls
/// under it. Which tabs it offers is the caller's decision: it depends on the profile role. With a
/// single tab, a visitor's map, there is no bar at all.
struct MainShell<Screen: View>: View {
    let destinations: [KAppDestination]
    @Binding var selection: KAppDestination
    @ViewBuilder let screen: (KAppDestination) -> Screen

    var body: some View {
        ZStack(alignment: .bottom) {
            KColor.background.ignoresSafeArea()

            screen(selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if destinations.count > 1 {
                KTabBar(destinations: destinations, selection: selection) { selection = $0 }
                    .padding(.horizontal, KMetrics.tabBarInset)
                    .padding(.bottom, KMetrics.tabBarBottom)
            }
        }
    }
}

/// The floating bar: Perfil, Semáforo, Inicio, Mapa, Horario, or the part of them a role sees.
struct KTabBar: View {
    @Environment(\.colorScheme) private var scheme
    let destinations: [KAppDestination]
    let selection: KAppDestination
    let onSelect: (KAppDestination) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(destinations) { tab in
                let active = tab == selection
                Button {
                    onSelect(tab)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: active ? tab.activeSymbol : tab.symbol)
                            .font(.system(size: 20, weight: active ? .semibold : .regular))
                            .frame(height: 24)
                        Text(tab.title)
                            .font(KType.tab.weight(active ? .semibold : .regular))
                    }
                    .foregroundStyle(active ? KColor.action : KColor.iconIdle)
                    .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 4)
        .frame(height: KMetrics.tabBarHeight)
        .background(KColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: KMetrics.tabBarRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KMetrics.tabBarRadius, style: .continuous)
                .stroke(KColor.borderSoft, lineWidth: 1)
        )
        .shadow(color: KColor.brand.opacity(scheme == .dark ? 0 : 0.20), radius: 13, x: 0, y: 8)
    }
}
