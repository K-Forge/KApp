import SwiftUI

/// Inicio (#315): the greeting, the next class and the whole day, from the timetable alone.
///
/// The four shortcuts that repeated the tab bar are gone. The time on screen follows the clock
/// while the screen is open. An account with no profile role is told why it sees so little.
struct HomeView: View {
    let workspace: Workspace
    @State private var showingLostFound = false
    @State private var showingDamageReports = false
    @State private var topSheet: TopSheet?
    @State private var openEvent: CampusEvent?
    /// The event being saved to the calendar from its row.
    @State private var addingEvent: CampusEvent?
    /// The block of the page the Pulse asks to see.
    @State private var target: String?
    /// The one instant, in the device's time (`AppClock.at` turns it into the app's), that the K, the line under the
    /// greeting and the day's card are all drawn at, so they never disagree. It moves on each new minute.
    @State private var tick = Date()
    /// The minute of today the finger asks about on "Tu día"; nil is the present.
    @State private var scrubbed: Int?
    @Environment(\.scenePhase) private var scenePhase
    /// False while another screen is over Inicio, so that the K stops.
    @State private var onScreen = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private func loadCampus() async {
        if workspace.destinations.contains(.map) { await workspace.campus.load() }
    }

    /// What the map points at, and whether the person comes from another building.
    private func focus(at now: Date) -> CampusMapFocus {
        let today: [ClassOccurrence] = if case .loaded(let weeks) = workspace.home.weeks {
            weeks.classes(on: now, calendar: workspace.home.calendar) ?? []
        } else {
            []
        }
        return CampusMapFocus.make(workspace.home.nowState(at: now), today: today)
    }

    /// The instant the page is drawn at: the present, or the time of today held on "Tu día".
    private var instant: Date {
        let now = AppClock.at(tick)
        guard let scrubbed else { return now }
        let calendar = workspace.home.calendar.calendar
        return calendar.date(byAdding: .minute, value: scrubbed, to: calendar.startOfDay(for: now)) ?? now
    }

    /// The campus at the top, when the role has a map, the service drew one and the letter leaves room for it.
    private func campusMap(at now: Date) -> ((CGFloat, CGFloat) -> AnyView)? {
        guard workspace.destinations.contains(.map), let geometry = workspace.campus.geometry,
              !typeSize.isAccessibilitySize else { return nil }
        let focus = focus(at: now)
        return { covered, page in
            AnyView(
                CampusBackdrop(geometry: geometry, focus: focus, header: covered) { workspace.showBuilding(focus.target) }
                    .frame(height: CampusBackdrop.height(typeSize, page: page))
                    .modifier(BackdropParallax())
            )
        }
    }

    var body: some View {
        InicioScreen(
            onRefresh: {
                async let profile: Void = workspace.reloadProfile()
                async let day: Void = workspace.home.load()
                async let campus: Void = loadCampus()
                async let events: Void = workspace.events.load()
                _ = await (profile, day, campus, events)
            },
            map: campusMap(at: instant),
            target: $target,
            topBar: { down in topBar(at: instant, down: down) }
        ) {
            if workspace.session.profileRole == .unassigned {
                NoRoleCard().clearsInicioBar()
            } else if workspace.destinations.contains(.schedule) {
                DayView(
                    model: workspace.home,
                    now: instant,
                    onOpenClass: { workspace.schedule.open($0) },
                    onDirections: workspace.destinations.contains(.map)
                        ? { workspace.act(on: .lesson($0, startsIn: nil, place: nil)) } : nil,
                    hasRoute: focus(at: instant).origin != nil,
                    scrubbed: scrubbed,
                    onScrub: { scrubbed = $0 },
                    events: workspace.events.today(at: instant)
                )
            } else {
                NoticeCard(
                    systemImage: "calendar",
                    title: "Tu cuenta no tiene horario de clases",
                    message: "Lo que necesites de la universidad lo encuentras en las otras pestañas."
                )
                .clearsInicioBar()
            }
            InicioEvents(
                model: workspace.events, now: instant,
                onOpen: { openEvent = $0 }, onAdd: { addingEvent = $0 },
                onDirections: workspace.destinations.contains(.map) ? { show($0) } : nil
            )
            .risesIn(1)
            // Every service, and what was taken out of the bar stays one tap away (#499).
            if !services.isEmpty { ServiceGrid(services: services).risesIn(2) }
            // The licence of the city's data (CC BY 4.0) asks to be named where the map is shown: at the foot of the
            // same page, whole, so nothing sits between the map and what is happening now.
            if campusMap(at: instant) != nil, let credit = workspace.campus.geometry?.credit {
                Text(credit).font(KFont.text(.caption2)).foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20)
                    .accessibilityHidden(true)
            }
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .task { await workspace.events.load() }
        // Apart from everything else: Inicio never waits for the map.
        .task { if workspace.destinations.contains(.map) { await workspace.campus.load() } }
        .task {
            while !Task.isCancelled {
                tick = Date()
                // To just past the next minute, when the times on screen change.
                let second = Calendar.current.component(.second, from: tick)
                try? await Task.sleep(for: .seconds(60 - second))
            }
        }
        .onChange(of: scenePhase) { if scenePhase == .active { tick = Date() } }
        .sheet(item: $topSheet) { sheet in topSheetContent(sheet) }
        .sheet(item: $openEvent) { event in
            EventSheet(event: event, model: workspace.events, onDirections: directions(to: event))
        }
        .sheet(item: $addingEvent) { event in
            CalendarEditor(event: event) { saved in
                if saved { workspace.events.markAdded(event.id) }
                addingEvent = nil
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showingLostFound) {
            if let model = workspace.lostFound { LostFoundView(model: model) { showingLostFound = false }.inFullScreenCover() }
        }
        .fullScreenCover(isPresented: $showingDamageReports) {
            if let model = workspace.damageReports { DamageReportsView(model: model) { showingDamageReports = false }.inFullScreenCover() }
        }
        .sheet(item: Binding(
            get: { workspace.schedule.openClass },
            set: { if $0 == nil { workspace.schedule.close() } }
        )) { occurrence in
            ClassSheet(model: workspace.schedule, occurrence: occurrence, onDirections: { workspace.showOnMap($0) })
                .presentationDetents([.medium, .large])
        }
    }

    /// The grid at the end of Inicio: only what this role may use. Shown even when the timetable could not be read.
    private var services: [InicioService] {
        var list: [InicioService] = []
        if workspace.destinations.contains(.map) {
            list.append(InicioService(icon: "magnifyingglass", title: BarContext.findRoomLabel, color: KColor.subject) { workspace.act(on: .findRoom) })
        }
        if workspace.lostFound != nil {
            list.append(InicioService(icon: "shippingbox", title: "Perdí algo", color: KColor.brandText) { showingLostFound = true })
        }
        if workspace.damageReports != nil {
            list.append(InicioService(icon: "wrench.and.screwdriver", title: "Reportar un daño", color: KColor.action) { showingDamageReports = true })
        }
        // Titles that are not the tabs' own: two buttons with one name cannot be told apart by voice.
        if workspace.destinations.contains(.semaphore) {
            list.append(InicioService(icon: "point.topleft.down.to.point.bottomright.curvepath", title: "Planear semestre", color: KColor.passed) { workspace.planSemester() })
        }
        if workspace.destinations.contains(.schedule) {
            list.append(InicioService(icon: "calendar", title: "Mi horario", color: KColor.subject) { workspace.open(.schedule) })
        }
        if workspace.destinations.contains(.profile) {
            list.append(InicioService(icon: "person.text.rectangle", title: "Mis datos", color: KColor.person) { workspace.open(.profile) })
        }
        if workspace.bar.removed.contains(.map) {
            list.append(InicioService(icon: "map", title: "El campus", color: KColor.brandText) { workspace.open(.map) })
        }
        return list
    }

    // MARK: - The Pulse and the bell

    private func topBar(at date: Date, down: Bool) -> FloatingTopBar {
        let state = workspace.home.nowState(at: date)
        let text = workspace.home.nowText(at: date)
        let live = workspace.events.live(at: date).first
        return FloatingTopBar(
            down: down, progress: text.progress, mood: KMood(state),
            moving: onScreen && scenePhase == .active && topSheet == nil && openEvent == nil && addingEvent == nil,
            short: text.short, headline: text.headline,
            onBell: { topSheet = .alerts }, onK: { topSheet = .now },
            pulse: PulseKind.of(state, live: live != nil), liveTitle: live?.title ?? "",
            onRoute: { leave(for: state) }, onLive: { showInDay(live, at: date) },
            unread: workspace.notices.unread(at: date), onNotices: { workspace.showingNotices = true }
        )
    }

    /// The way to the class that is close; without a map, what is happening now.
    private func leave(for state: NowState) {
        if case .startingSoon(let lesson, _, _, _, _, _) = state, workspace.destinations.contains(.map) {
            workspace.act(on: .lesson(lesson, startsIn: nil, place: nil))
        } else {
            topSheet = .now
        }
    }

    /// The event against the day, or its detail where the day is not drawn as a strip.
    private func showInDay(_ event: CampusEvent?, at date: Date) {
        let classes: [ClassOccurrence] = if case .loaded(let weeks) = workspace.home.weeks {
            weeks.classes(on: date, calendar: workspace.home.calendar) ?? []
        } else {
            []
        }
        if workspace.destinations.contains(.schedule), classes.contains(where: DayPlan.isTimed), typeSize < .xxLarge {
            target = DayView.stripID
        } else {
            openEvent = event
        }
    }

    private func show(_ event: CampusEvent) {
        if let target = event.target {
            workspace.showOnMap(target)
        } else {
            workspace.showBuilding(event.buildingCode)
        }
    }

    private func directions(to event: CampusEvent) -> (() -> Void)? {
        guard workspace.destinations.contains(.map), event.target != nil || event.buildingCode != nil else { return nil }
        return {
            openEvent = nil
            show(event)
        }
    }

    @ViewBuilder private func topSheetContent(_ sheet: TopSheet) -> some View {
        switch sheet {
        case .now:
            NowSheet(
                text: workspace.home.nowText(at: AppClock.at(tick)),
                hasRoute: focus(at: AppClock.at(tick)).origin != nil,
                onDirections: workspace.destinations.contains(.map)
                    ? { lesson in
                        topSheet = nil
                        workspace.act(on: .lesson(lesson, startsIn: nil, place: nil))
                    } : nil,
                readsEvents: workspace.events.isConnected
            )
            .presentationDetents([.medium, .large])
        case .alerts:
            AlertsSheet().presentationDetents([.fraction(0.3), .medium, .large])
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

/// The campus moves a little slower than the page and grows slightly as the page is read down. Still with "reduce motion".
private struct BackdropParallax: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let still = reduceMotion
        content.visualEffect { view, proxy in
            let read = still ? 0 : max(0, -proxy.frame(in: .scrollView).minY)
            return view
                .scaleEffect(1 + min(read, 300) / 1500)
                .offset(y: min(read, 300) * 0.15)
        }
    }
}
