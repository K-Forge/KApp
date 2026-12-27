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
    /// The device's time the band was last drawn at, which `AppClock.at` turns into the app's. The band redraws with it.
    @State private var tick = Date()

    private var greeting: Greeting {
        if case .loaded(let profile) = workspace.profile { return Greeting(profile) }
        return .unknown
    }

    /// The semáforo's summary, for a student only: nobody else has one to read.
    private func loadSemester() async {
        if workspace.destinations.contains(.semaphore) { await workspace.semester.load() }
    }

    var body: some View {
        BandScreen(
            title: greeting.title,
            onRefresh: {
                async let profile: Void = workspace.reloadProfile()
                async let day: Void = workspace.home.load()
                async let semester: Void = loadSemester()
                _ = await (profile, day, semester)
            },
            leading: AnyView(TimelineView(.everyMinute) { context in livingK(at: context.date) }),
            subtitle: nowText(at: tick).short,
            trailing: {
                HStack(spacing: 0) {
                    BellButton { topSheet = .alerts }
                    avatar
                }
            }
        ) {
            if workspace.session.profileRole == .unassigned {
                NoRoleCard()
            } else if workspace.destinations.contains(.schedule) {
                TimelineView(.everyMinute) { context in
                    DayView(
                        model: workspace.home,
                        now: AppClock.at(context.date),
                        onOpenClass: { workspace.schedule.open($0) },
                        onOpenDay: { date in
                            Task {
                                await workspace.schedule.openDay(date)
                                workspace.open(.schedule)
                            }
                        }
                    )
                }
                // Only a student has a semáforo; nothing is drawn until it was read, and never a zero.
                if workspace.destinations.contains(.semaphore), let figures = workspace.semester.figures {
                    SemesterCard(figures: figures) { workspace.open(.semaphore) }
                }
                if workspace.lostFound != nil || workspace.damageReports != nil { moreSection }
            } else {
                NoticeCard(
                    systemImage: "calendar",
                    title: "Tu cuenta no tiene horario de clases",
                    message: "Lo que necesites de la universidad lo encuentras en las otras pestañas."
                )
            }
        }
        .task { await loadSemester() }
        .task {
            // The subtitle under the greeting follows the clock too.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                tick = Date()
            }
        }
        .sheet(item: $topSheet) { sheet in topSheetContent(sheet) }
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

    /// "Más", at the end of Inicio: what is not a tab. Only for a role that may use it; shown even when the timetable could not be read.
    private var moreSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Más").font(KType.section).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            if workspace.lostFound != nil {
                moreRow(icon: "shippingbox", title: "Objetos perdidos", subtitle: "Busca lo que perdiste o entrega lo que encontraste") { showingLostFound = true }
            }
            if workspace.damageReports != nil {
                moreRow(icon: "wrench.and.screwdriver", title: "Reportar un daño", subtitle: "Di qué se dañó y dónde, y mira si ya lo reportaron") { showingDamageReports = true }
            }
        }
        .padding(.top, 22)
    }

    private func moreRow(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(KColor.brandText)
                    .frame(width: 40, height: 40)
                    .background(KColor.brandText.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(KType.rowTitle).foregroundStyle(KColor.text)
                    Text(subtitle).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(KType.label).foregroundStyle(KColor.textSoft).accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .kCard(elevated: false)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - The K, the bell and the avatar

    private func nowState(at date: Date) -> NowState {
        let now = AppClock.at(date)
        let calendar = workspace.home.calendar
        guard case .loaded(let weeks) = workspace.home.weeks else {
            return NowModel.state(weeks: nil, now: now, calendar: calendar)
        }
        let todays = weeks.classes(on: now, calendar: calendar) ?? []
        return NowModel.state(weeks: weeks, now: now, calendar: calendar) { target in
            Leave.previousInOtherBuilding(todays, target)
                .flatMap { Leave.key($0, target) }
                .flatMap { workspace.home.walks?.minutes[$0] }
        }
    }

    private func nowText(at date: Date) -> NowText {
        NowText.make(nowState(at: date), now: AppClock.at(date), calendar: workspace.home.calendar) { occurrence in
            RoomText.text(room: occurrence.room, name: workspace.home.rooms?.name(for: occurrence), place: nil)
        }
    }

    private func livingK(at date: Date) -> some View {
        let state = nowState(at: date)
        let text = nowText(at: date)
        var urgent = false
        if case .startingSoon(_, _, let leaveIn, _, _, _) = state, leaveIn == 0 { urgent = true }
        return LivingK(progress: text.progress, urgent: urgent, label: "Qué pasa ahora: \(text.headline)") { topSheet = .now }
    }

    @ViewBuilder private func topSheetContent(_ sheet: TopSheet) -> some View {
        switch sheet {
        case .now:
            NowSheet(text: nowText(at: tick)) { occurrence in
                afterSheet { workspace.schedule.open(occurrence) }
            }
            .presentationDetents([.medium, .large])
        case .alerts:
            AlertsSheet().presentationDetents([.fraction(0.3), .medium])
        case .account:
            AccountSheet(
                name: greeting.title == "Hola" ? "Tu cuenta" : accountName,
                detail: accountDetail,
                onProfile: { afterSheet { workspace.open(.profile) } },
                onLostFound: workspace.lostFound == nil ? nil : { afterSheet { showingLostFound = true } },
                onDamageReports: workspace.damageReports == nil ? nil : { afterSheet { showingDamageReports = true } }
            )
            .presentationDetents([.medium])
        }
    }

    /// Closes the top sheet and, once it is gone, does `then`: a sheet that is dismissed and another that is presented in
    /// the same moment is a presentation SwiftUI drops.
    private func afterSheet(_ then: @escaping () -> Void) {
        topSheet = nil
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            then()
        }
    }

    private var accountName: String {
        if case .loaded(let profile) = workspace.profile { return profile.fullName }
        return "Tu cuenta"
    }

    private var accountDetail: String? {
        guard case .loaded(let profile) = workspace.profile, let academic = profile.academic else { return nil }
        return "\(academic.programName), semestre \(academic.currentLevel)"
    }

    private var avatar: some View {
        Button { topSheet = .account } label: {
            ProfileAvatar(photo: workspace.photo?.image, initials: greeting.initials, size: 34, onBand: true)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tu cuenta")
        .accessibilityValue(workspace.photo?.hasPhoto == true ? "con tu foto" : "")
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
