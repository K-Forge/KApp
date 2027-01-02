import Foundation
import Observation

/// Whether somebody is signed in, and everything that only exists while they are.
@Observable
@MainActor
final class AppModel {

    /// Set while signed in. A new one per sign-in, so a second account never sees the first one's.
    private(set) var workspace: Workspace?

    /// Why the person is looking at the login when it was not their choice: "Tu sesión expiró".
    private(set) var signedOutNotice: String?

    /// The example of `GET /api/users/me` the mocks answer with. Kept across launches.
    var mockProfile: MockProfile {
        didSet { defaults.set(mockProfile.rawValue, forKey: Self.mockProfileKey) }
    }

    let environment: APIEnvironment
    let services: Services
    let microsoft: MicrosoftSignIn
    let sessions: SessionManager
    private let defaults: UserDefaults
    /// The offline copies; nil where a test gives none.
    private let offline: OfflineCache?

    private static let mockProfileKey = "KAppMockProfile"

    init(
        environment: APIEnvironment,
        services: Services,
        microsoft: MicrosoftSignIn,
        sessions: SessionManager,
        defaults: UserDefaults = .standard,
        offline: OfflineCache? = nil
    ) {
        self.offline = offline
        self.environment = environment
        self.services = services
        self.microsoft = microsoft
        self.sessions = sessions
        self.defaults = defaults
        mockProfile = defaults.string(forKey: Self.mockProfileKey).flatMap(MockProfile.init(rawValue:)) ?? .student

        sessions.onEnded = { [weak self] expired in
            guard let self else { return }
            let visitor = self.workspace?.session.isVisitor ?? false
            self.close(notice: expired ? (visitor ? Self.passOverNotice : APIError.unauthorized.userMessage) : nil)
        }
        if sessions.passEndedWhileClosed { signedOutNotice = Self.passOverNotice }
        // Whoever left the copies is not signed in any more.
        if sessions.session == nil { offline?.clear() }
        // A session kept from an earlier launch opens straight into its tabs; the profile is read
        // again behind them, now, not when Perfil happens to open. A read already under way is
        // shared, so opening Perfil meanwhile does not ask twice.
        if let saved = sessions.session {
            let opened = makeWorkspace(saved, profile: saved.isVisitor ? .none : .loading)
            workspace = opened
            if !saved.isVisitor {
                Task { [weak opened] in await opened?.reloadProfile() }
            }
        }
    }

    /// The app as it runs on a phone. The demo build passes its own environment and a session that
    /// answers from files: this is the one place the two differ.
    static func live(
        environment: APIEnvironment = .fromLaunchConfiguration(),
        microsoft: MicrosoftSignIn? = nil,
        urlSession: URLSession = .shared,
        events: CampusEventsSource? = nil,
        notices: NoticesSource? = nil
    ) -> AppModel {
        let client = APIClient(environment: environment, urlSession: urlSession)
        // Filled in below: the profile service asks the model which example to request.
        weak var model: AppModel?
        let services = Services(
            auth: RemoteAuthService(client: client),
            profile: RemoteProfileService(client: client, mockExample: {
                guard let model, model.environment.isMock else { return nil }
                return model.mockProfile.rawValue
            }),
            schedule: RemoteScheduleService(client: client),
            map: RemoteMapService(client: client),
            semaphore: RemoteSemaphoreService(client: client),
            lostFound: RemoteLostFoundService(client: client),
            damageReports: RemoteDamageReportService(client: client),
            visitorPasses: RemoteVisitorPassService(client: client),
            avatar: LocalAvatar.standard(),
            events: events,
            notices: notices
        )
        let store = KeychainSessionStore()
        // Before the session is read: what an earlier install left in the Keychain is not anybody's here.
        let offline = OfflineCache.standard()
        InstallMark.standard.check {
            offline.clear()
            return store.delete()
        }
        // `-KAppResetSession YES` in the scheme's arguments starts at the login.
        if UserDefaults.standard.bool(forKey: "KAppResetSession") {
            store.clear()
        }
        let sessions = SessionManager(auth: services.auth, store: store)
        client.tokens = sessions
        let app = AppModel(
            environment: environment,
            services: services,
            microsoft: microsoft ?? MicrosoftSignInChoice.forLaunch(environment),
            sessions: sessions,
            offline: offline
        )
        model = app
        return app
    }

    var offersVisitorPass: Bool { services.visitorPasses != nil }

    /// The form for a visitor's pass, or nil where this build has no such service. A new one each time it opens, so nothing
    /// of a form closed before is still in memory.
    func visitorPassModel() -> VisitorPassModel? {
        services.visitorPasses.map { service in VisitorPassModel(service: service) { [weak self] token in await self?.start(token) } }
    }

    /// What the login says when a visitor's pass ran out: it is not renewed, so nothing is retried.
    static let passOverNotice = "Tu pase de visitante terminó. Si necesitas volver a entrar, pide otro código en Recepción."

    /// What a visitor's pass makes the app open on: the map alone, and a way to ask when it ends.
    func checkVisitorPass() { sessions.endPassIfOver() }

    /// Opens the app for `token`.
    ///
    /// The profile is waited for, so the first screen already has the right tabs. If it fails, the
    /// token's roles stand in and Perfil offers to try again: refusing entry over the profile would
    /// be worse than showing the tabs the token says. A visitor has no profile to ask for.
    func start(_ token: TokenResponse) async {
        // A new sign-in, or a visitor's pass, starts with no copy of anybody.
        offline?.clear()
        let session = sessions.start(token)
        var profile = Workspace.ProfileState.none
        if !session.isVisitor {
            do {
                let loaded = try await services.profile.myProfile()
                sessions.setProfileRoles(loaded.roles)
                profile = .loaded(loaded)
            } catch {
                profile = .failed(error as? APIError ?? .unreadableResponse)
            }
        }
        guard let current = sessions.session else { return }
        signedOutNotice = nil
        workspace = makeWorkspace(current, profile: profile)
    }

    /// Revokes the session on the server and returns to the login.
    func signOut() async {
        await sessions.signOut()
        close(notice: nil)
    }

    /// "Salir" on a visitor's Mapa: the pass is forgotten at once, from the Keychain and from memory, with no call to the server.
    /// Only for a visitor: anyone else signs out through `signOut()`, which revokes the session.
    func leaveAsVisitor() {
        guard workspace?.session.isVisitor == true else { return }
        sessions.leavePass()
    }

    func clearSignedOutNotice() {
        signedOutNotice = nil
    }

    private func close(notice: String?) {
        offline?.clear()
        guard workspace != nil else { return }
        signedOutNotice = notice
        workspace = nil
    }

    private func makeWorkspace(_ session: Session, profile: Workspace.ProfileState) -> Workspace {
        // A read that outlives its workspace (sign-out, then another account) must not write its
        // roles into the session that replaced it.
        weak var made: Workspace?
        // A visitor keeps nothing.
        let copies = session.isVisitor ? nil : offline?.account(session.userId)
        let workspace = Workspace(session: session, profile: profile, services: services, copies: copies) { [weak self] roles in
            guard let made, self?.workspace === made else { return }
            self?.sessions.setProfileRoles(roles)
        }
        made = workspace
        return workspace
    }
}

/// The signed-in app: who it is, which tab is showing, and the profile behind both.
@Observable
@MainActor
final class Workspace {
    enum ProfileState: Equatable {
        /// A visitor's pass, which has no profile behind it.
        case none
        /// A session restored from the Keychain, before the profile answers again.
        case loading
        case loaded(UserProfile)
        case failed(APIError)
    }

    private(set) var session: Session
    private(set) var profile: ProfileState
    var selectedTab: KAppDestination
    /// The bottom bar as this account arranged it (#499).
    private(set) var bar: BarLayout
    /// Whether "Personalizar la barra" is open.
    var editingBar = false
    private let barStore: UserDefaults
    /// Horario's state. Born with the workspace, so a second account never sees the first one's.
    let schedule: ScheduleModel
    /// The university's events, read for Inicio.
    let events: EventsModel
    /// The university's notices, behind every tab.
    let notices: NoticesModel
    var showingNotices = false
    /// The live event whose card on Mapa was put away.
    var hiddenEventID: String?
    /// Inicio's reading of the same timetable.
    let home: HomeModel
    /// The semáforo's state, born with the workspace like Horario's.
    let semaphore: SemaphoreModel
    /// Inicio's "Tu semestre": the semáforo's summary.
    let semester: SemesterModel
    /// Mapa's state: the buildings read and the floors kept, born with the workspace.
    let map: MapModel
    /// The campus Inicio draws behind its band.
    let campus: CampusMapModel
    /// Lost objects, born with the workspace; nil where the build has no such service or the role may not use it.
    let lostFound: LostFoundModel?
    /// Damage reports, born with the workspace; nil where the build has no such service or the role may not use it.
    let damageReports: DamageReportsModel?
    /// The profile photo kept on this phone, born with the workspace; nil for a visitor, who has no profile, and where the build has no store.
    let photo: ProfilePhotoModel?

    /// When a visitor's pass ends, as Mapa says it; nil for a session that renews.
    func passEnd(now: Date = Date()) -> VisitorPassEnd? {
        session.isVisitor ? VisitorPassEnd(endsAt: session.accessExpiresAt, now: now) : nil
    }

    private let services: Services
    private let copies: OfflineCache.Account?
    /// When the profile on screen was saved; nil when it came from the server.
    private(set) var profileSavedAt: Date?
    private let onProfileRoles: ([String]) -> Void

    init(
        session: Session,
        profile: ProfileState,
        services: Services,
        copies: OfflineCache.Account? = nil,
        onProfileRoles: @escaping ([String]) -> Void = { _ in },
        barStore: UserDefaults = .standard
    ) {
        self.barStore = barStore
        bar = BarLayout(
            offered: KAppDestination.visible(to: session.profileRole),
            saved: barStore.stringArray(forKey: BarLayout.key(account: session.userId))
        )
        self.copies = copies
        self.session = session
        self.services = services
        self.profile = profile
        let walks = Walks(map: services.map)
        let rooms = RoomNames(map: services.map)
        schedule = ScheduleModel(service: services.schedule, map: services.map, walks: walks, rooms: rooms, copies: copies)
        home = HomeModel(service: services.schedule, walks: walks, rooms: rooms, copies: copies)
        let events = EventsModel(source: services.events, account: session.userId, defaults: barStore)
        self.events = events
        home.events = { events.today(at: $0) }
        notices = NoticesModel(source: services.notices, account: session.userId, defaults: barStore)
        semaphore = SemaphoreModel(service: services.semaphore, copies: copies)
        semester = SemesterModel(service: services.semaphore)
        map = MapModel(service: services.map)
        campus = CampusMapModel(service: services.map)
        home.buildingName = { [campus] code in campus.geometry?.building(code)?.name }
        lostFound = services.lostFound.flatMap { canUseLostAndFound(session.profileRole) ? LostFoundModel(service: $0, map: services.map) : nil }
        damageReports = services.damageReports.flatMap { canUseDamageReports(session.profileRole) ? DamageReportsModel(service: $0, map: services.map) : nil }
        photo = session.isVisitor ? nil : services.avatar.map { ProfilePhotoModel(store: $0) }
        if case .loaded(let loaded) = profile {
            photo?.useAccount(loaded.id)
            copies?.save(loaded, as: "profile")
        }
        self.onProfileRoles = onProfileRoles
        selectedTab = KAppDestination.visible(to: session.profileRole).contains(.home) ? .home : .map
    }

    /// The tabs of this session's profile role, in bar order.
    var destinations: [KAppDestination] { KAppDestination.visible(to: session.profileRole) }

    /// The tabs to draw: the account's, plus the screen on show when it was taken out of the bar, so the active tab
    /// always has its name.
    var barTabs: [KAppDestination] {
        bar.tabs.contains(selectedTab) || !destinations.contains(selectedTab) ? bar.tabs : bar.tabs + [selectedTab]
    }

    func arrangeBar(_ layout: BarLayout) {
        bar = layout
        barStore.set(layout.saved, forKey: BarLayout.key(account: session.userId))
    }

    /// A role that changed offers other screens; what was kept and still applies stays.
    private func rebuildBar() {
        bar = BarLayout(offered: destinations, saved: barStore.stringArray(forKey: BarLayout.key(account: session.userId)))
    }

    /// "Cómo llegar": the room of a class on Mapa, opened the same way as a search result.
    func showOnMap(_ target: SpaceTarget) {
        guard destinations.contains(.map) else { return }
        schedule.close()
        map.search.clear()
        selectedTab = .map
        Task { await map.open(target, withDirections: true) }
    }

    /// What the capsule beside the folded bar offers, from what Inicio read; nil for a role with no map.
    func barContext(now: Date = AppClock.now()) -> BarContext? {
        BarContext.make(weeks: home.weeks, calendar: home.calendar, now: now, hasMap: destinations.contains(.map), rooms: home.rooms)
    }

    /// The capsule was tapped: a class's room on Mapa with directions, or Mapa with its search ready.
    func act(on context: BarContext) {
        switch context {
        case .findRoom:
            guard destinations.contains(.map) else { return }
            selectedTab = .map
            map.search.askForFocus()
        case .lesson(let occurrence, _, _):
            guard destinations.contains(.map) else { return }
            guard let number = occurrence.room, let building = occurrence.buildingCode else {
                // No room or no mapped building: nothing to point at, so the way to look for one.
                act(on: .findRoom)
                return
            }
            Task { [services] in
                if let space = try? await services.map.space(room: number, buildingCode: building) {
                    showOnMap(space.target)
                } else {
                    act(on: .findRoom)
                }
            }
        }
    }

    /// Inicio's map was tapped: Mapa, on that building when there is one.
    func showBuilding(_ code: String?) {
        guard destinations.contains(.map) else { return }
        selectedTab = .map
        guard let code else { return }
        map.showsCampus = false
        Task {
            await map.load()
            await map.choose(building: code)
        }
    }

    func open(_ destination: KAppDestination) {
        guard destinations.contains(destination) else { return }
        selectedTab = destination
    }

    /// Semáforo, already in Planear: what Inicio's "Planear semestre" promises.
    func planSemester() {
        guard destinations.contains(.semaphore) else { return }
        open(.semaphore)
        Task {
            await semaphore.load()
            guard case .loaded = semaphore.state, !semaphore.planning else { return }
            await semaphore.startPlanning(defaultName: "Mi plan")
        }
    }

    /// Reads the profile again. Its roles replace the session's, so a role an administrator gave
    /// since the sign-in shows up without signing in again.
    ///
    /// One read at a time: a call that arrives while one is under way waits for it instead of
    /// asking the server again.
    func reloadProfile() async {
        guard !session.isVisitor else { return }
        if let reading { return await reading.value }
        let task = Task { await self.readProfile() }
        reading = task
        await task.value
        if reading == task { reading = nil }
    }

    private var reading: Task<Void, Never>?

    private func readProfile() async {
        do {
            let loaded = try await services.profile.myProfile()
            profile = .loaded(loaded)
            profileSavedAt = nil
            copies?.save(loaded, as: "profile")
            photo?.useAccount(loaded.id)
            session.profileRoles = loaded.roles
            onProfileRoles(loaded.roles)
            rebuildBar()
            if !destinations.contains(selectedTab) { selectedTab = destinations.first ?? .map }
        } catch {
            let failure = error as? APIError ?? .unreadableResponse
            if failure == .forbidden || failure == .notFound { copies?.remove("profile") }
            if case .loaded = profile { return }
            // A copy changes no roles: the session keeps the ones it has.
            if failure == .offline, let kept = copies?.read(UserProfile.self, from: "profile") {
                profile = .loaded(kept.value)
                profileSavedAt = kept.savedAt
                photo?.useAccount(kept.value.id)
                return
            }
            profile = .failed(failure)
        }
    }
}
