import SwiftUI

/// The login, or the signed-in app. Nothing else decides which.
struct RootView: View {
    let app: AppModel
    // Held here rather than built in `body`, which runs again on every change.
    @State private var login: LoginViewModel
    @AppStorage(Appearance.key) private var appearance = Appearance.system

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
        // Text with no font of its own is the app's typeface too.
        .environment(\.font, KFont.text(.body))
        .onAppear { appearance.apply() }
        .onChange(of: appearance) { _, chosen in chosen.apply() }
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
        // The capsule beside the folded bar counts down with the clock, so it is worked out once a minute.
        TimelineView(.everyMinute) { timeline in
            shell(context: workspace.barContext(now: AppClock.at(timeline.date)))
        }
    }

    private func shell(context: BarContext?) -> some View {
        NoticesDrawer(model: workspace.notices, isOpen: $workspace.showingNotices) {
            MainShell(
                destinations: workspace.barTabs,
                selection: $workspace.selectedTab,
                context: context,
                onContext: { workspace.act(on: $0) },
                hidesBar: workspace.editingBar,
                onLongPress: { workspace.editingBar = true }
            ) { destination in
                switch destination {
                case .home: HomeView(workspace: workspace)
                case .profile: ProfileView(workspace: workspace, onSignOut: onSignOut)
                case .schedule: ScheduleView(model: workspace.schedule, onDirections: { workspace.showOnMap($0) })
                case .semaphore: SemaphoreView(model: workspace.semaphore)
                case .map: MapView(model: workspace.map, campus: workspace.campus, damageReports: workspace.damageReports, passEnd: workspace.passEnd(), onLeavePass: workspace.session.isVisitor ? onLeavePass : nil)
                }
            }
            // Inicio has its own button; Horario and Mapa get the tab on the edge.
            .overlay(alignment: .leading) {
                if workspace.selectedTab == .schedule || workspace.selectedTab == .map {
                    NoticesEdge(unread: workspace.notices.unread(at: AppClock.now())) { workspace.showingNotices = true }
                        // On Mapa, under the column of floors, which starts at the top.
                        .offset(y: workspace.selectedTab == .map ? 170 : 0)
                }
            }
            .overlay {
                if workspace.selectedTab == .map, workspace.map.search.state == .idle, let event = workspace.events.live(at: AppClock.now()).first {
                    MapEventCard(
                        event: event, hidden: workspace.hiddenEventID == event.id, compact: !workspace.map.showsCampus,
                        onHide: { workspace.hiddenEventID = event.id }, onShow: { workspace.hiddenEventID = nil },
                        onOpen: {
                            if let target = event.target { workspace.showOnMap(target) } else { workspace.showBuilding(event.buildingCode) }
                        }
                    )
                }
            }
        }
        .overlay {
            if workspace.editingBar {
                BarEditor(layout: workspace.bar, onChange: { workspace.arrangeBar($0) }, onDone: { workspace.editingBar = false })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: workspace.editingBar)
        .sensoryFeedback(.impact, trigger: workspace.editingBar)
    }
}
