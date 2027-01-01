import XCTest
@testable import KApp

/// What Inicio, Horario and Perfil keep for a start without network, and when it goes.
@MainActor
final class OfflineCopiesTests: XCTestCase {
    private final class Profile: ProfileService {
        var answer: Result<UserProfile, APIError> = .failure(.offline)
        func myProfile() async throws -> UserProfile { try answer.get() }
    }

    private final class Auth: AuthService {
        func signInWithMicrosoft(idToken: String) async throws -> TokenResponse { throw APIError.offline }
        func refresh(refreshToken: String) async throws -> TokenResponse { throw APIError.unauthorized }
        func logout(refreshToken: String) async throws {}
    }

    private var folder: URL!
    private var cache: OfflineCache!
    private let keys = MemoryOfflineKeys()
    private let calendar = ScheduleCalendar()
    private let monday = "2026-09-21"

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("copies-\(UUID().uuidString)", isDirectory: true)
        cache = OfflineCache(folder: folder, keys: keys)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private var now: Date { calendar.date(monday)! }
    private var week: WeekAgenda { ScheduleFixtures.week(start: monday, end: "2026-09-27", monday: [ScheduleFixtures.occurrence()]) }
    private var hasCopies: Bool { FileManager.default.fileExists(atPath: folder.path) }

    private func example<Value: Decodable>(_ type: Value.Type, _ path: String) throws -> Value {
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api/\(path)")
        return try JSONDecoder().decode(type, from: Data(contentsOf: assets))
    }

    private func roundTrip<Value: Codable & Equatable>(_ value: Value, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(try JSONDecoder().decode(Value.self, from: JSONEncoder().encode(value)), value, file: file, line: line)
    }

    func testTheExampleAnswersSurviveBeingKept() throws {
        try roundTrip(try example(WeekAgenda.self, "schedule/me/week.json"))
        for role in ["student", "professor", "staffAdmin", "unassigned"] {
            try roundTrip(try example(UserProfile.self, "users/me.\(role).json"))
        }
        try roundTrip(ScheduleFixtures.schedule())
        try roundTrip(ScheduleFixtures.week(start: monday, end: "2026-09-27", monday: [ScheduleFixtures.occurrence(room: nil, building: nil)]))
    }

    // MARK: Inicio and Horario

    private func readInicio(_ answer: Result<WeekAgenda, APIError>) async -> HomeModel {
        let service = StubSchedule()
        service.weeks[monday] = answer
        let model = HomeModel(service: service, copies: cache.account("user-a"), calendar: calendar)
        await model.load(now: now)
        return model
    }

    func testInicioWithoutNetworkShowsTheKeptWeekAndSaysFromWhen() async {
        _ = await readInicio(.success(week))

        let later = await readInicio(.failure(.offline))

        guard case .loaded(let kept) = later.weeks else { return XCTFail("\(later.weeks)") }
        XCTAssertEqual(kept.today, week)
        XCTAssertTrue(later.isStale)
    }

    func testARefusalNeverShowsTheCopyAndTakesItAway() async {
        for refusal in [APIError.forbidden, .notFound] {
            _ = await readInicio(.success(week))
            _ = await readInicio(.failure(refusal))

            let later = await readInicio(.failure(.offline))

            XCTAssertEqual(later.weeks, .failed(.offline), "\(refusal)")
        }
    }

    func testAnUnauthorizedAnswerShowsNoCopy() async {
        _ = await readInicio(.success(week))
        let later = await readInicio(.failure(.unauthorized))
        XCTAssertEqual(later.weeks, .failed(.unauthorized))
    }

    func testHorarioWithoutNetworkShowsTheKeptWeekAndSaysFromWhen() async {
        let service = StubSchedule()
        service.weeks[monday] = .success(week)
        let defaults = UserDefaults(suiteName: "copies-\(UUID().uuidString)")!
        func model() -> ScheduleModel {
            ScheduleModel(service: service, map: StubMap(), copies: cache.account("user-a"), today: now, calendar: calendar, defaults: defaults)
        }
        let first = model()
        await first.load()
        XCTAssertNil(first.staleSince)

        service.weeks[monday] = .failure(.offline)
        let later = model()
        await later.load()

        XCTAssertEqual(later.week, .loaded(week))
        XCTAssertNotNil(later.staleSince)
    }

    func testAWeekThatIsOverLosesItsCopy() async {
        let session = cache.account("user-a")
        session.save(week, as: "week-2026-09-14")
        session.save(week, as: "week-2026-09-28")
        session.save(week, as: "profile")

        _ = await readInicio(.success(week))

        XCTAssertNil(session.read(WeekAgenda.self, from: "week-2026-09-14"))
        XCTAssertNotNil(session.read(WeekAgenda.self, from: "week-\(monday)"))
        XCTAssertNotNil(session.read(WeekAgenda.self, from: "week-2026-09-28"))
        XCTAssertNotNil(session.read(WeekAgenda.self, from: "profile"))
    }

    // MARK: Semáforo

    private func stubSemaphore() throws -> StubSemaphore {
        let stub = StubSemaphore()
        let semaphore = try example(StudentSemaphore.self, "semaphore/me.json")
        stub.semaphore = .success(semaphore)
        stub.pensums[semaphore.pensumCode] = try example(Pensum.self, "catalog/pensums/\(semaphore.pensumCode).json")
        stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: semaphore.pensumCode, primary: true, placements: [])])
        return stub
    }

    private func openSemaphore(_ stub: StubSemaphore) async -> SemaphoreModel {
        let model = SemaphoreModel(service: stub, copies: cache.account("user-a"))
        await model.load()
        return model
    }

    func testTheSemaforoWithoutNetworkShowsTheKeptOneAndSaysFromWhen() async throws {
        let stub = try stubSemaphore()
        let first = await openSemaphore(stub)
        XCTAssertNil(first.staleSince)

        stub.semaphore = .failure(.offline)
        let later = await openSemaphore(stub)

        guard case .loaded(let data) = later.state else { return XCTFail("\(later.state)") }
        XCTAssertNotNil(later.staleSince)
        XCTAssertEqual(data.plan?.id, "p1")
    }

    func testPlansThatWereNotReadDoNotReplaceTheKeptOnes() async throws {
        let stub = try stubSemaphore()
        _ = await openSemaphore(stub)
        stub.plans = .failure(.server(status: 500))
        _ = await openSemaphore(stub)

        stub.semaphore = .failure(.offline)
        let later = await openSemaphore(stub)

        XCTAssertEqual(later.plans.map(\.id), ["p1"])
    }

    func testPlanearOverAKeptCopyReadsThePlansBeforeCreatingOne() async throws {
        let stub = try stubSemaphore()
        let server = try stub.plans.get()
        stub.plans = .success([])
        _ = await openSemaphore(stub)
        stub.semaphore = .failure(.offline)
        let model = await openSemaphore(stub)

        // The network is back, with a plan the copy does not know.
        stub.plans = .success(server)
        await model.startPlanning(defaultName: "Mi plan")

        XCTAssertEqual(model.shownPlan?.id, "p1")
        XCTAssertEqual(stub.created, 0)
        XCTAssertNotNil(model.staleSince, "what is drawn is still the copy")
    }

    func testNoSemaforoOrARefusalTakesTheCopyAway() async throws {
        for refusal in [APIError.notFound, .forbidden] {
            let stub = try stubSemaphore()
            _ = await openSemaphore(stub)
            stub.semaphore = .failure(refusal)
            _ = await openSemaphore(stub)

            stub.semaphore = .failure(.offline)
            let later = await openSemaphore(stub)

            XCTAssertEqual(later.state, .failed(.offline), "\(refusal)")
        }
    }

    // MARK: The session

    private let student = TokenResponse(accessToken: "a", tokenType: "Bearer", expiresIn: 900, refreshToken: "r", refreshExpiresIn: 86400, userId: "user-a", roles: ["ROLE_STUDENT"])
    private let pass = TokenResponse(accessToken: "p", tokenType: "Bearer", expiresIn: 900, refreshToken: nil, refreshExpiresIn: nil, userId: "visitor:1", roles: ["ROLE_GUEST"])

    private func app(store: MemorySessionStore, profile: Profile = Profile(), offline: OfflineCache? = nil) -> AppModel {
        AppModel(
            environment: .mock,
            services: Services(auth: Auth(), profile: profile, schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: Auth(), store: store),
            defaults: UserDefaults(suiteName: "copies-\(UUID().uuidString)")!,
            offline: offline ?? cache
        )
    }

    private func keepSomething() { cache.account("user-a").save(week, as: "week-\(monday)") }

    /// A second instance, as after closing the app: it remembers no account, and clears all the same.
    func testOpeningWithoutASessionLeavesNoCopy() {
        keepSomething()
        _ = app(store: MemorySessionStore(), offline: OfflineCache(folder: folder, keys: keys))
        XCTAssertFalse(hasCopies)
    }

    func testANewSignInAndAVisitorStartWithoutTheCopiesOfAnybody() async {
        for token in [student, pass] {
            let app = app(store: MemorySessionStore())
            keepSomething()
            await app.start(token)
            XCTAssertFalse(hasCopies, token.userId)
        }
    }

    func testAVisitorKeepsNothing() async {
        let app = app(store: MemorySessionStore())
        await app.start(pass)
        await app.workspace?.home.load(now: now)
        XCTAssertFalse(hasCopies)
    }

    func testSigningOutLeavesNoCopyNorKey() async {
        let profile = Profile()
        profile.answer = Result { try example(UserProfile.self, "users/me.student.json") }.mapError { _ in APIError.unreadableResponse }
        let app = app(store: MemorySessionStore(), profile: profile)
        await app.start(student)
        XCTAssertTrue(hasCopies, "the profile read at the sign-in is kept")

        await app.signOut()

        XCTAssertFalse(hasCopies)
        XCTAssertNil(keys.key)
    }

    func testTheKeptSemaforoGoesWithTheSessionAndWithAnotherAccount() async throws {
        let stub = try stubSemaphore()
        let kept = folder.appendingPathComponent("\(SemaphoreCopy.name).sealed").path
        let app = app(store: MemorySessionStore())
        for leave in [{ await app.signOut() }, { await app.start(self.pass) }] {
            await app.start(student)
            _ = await openSemaphore(stub)
            XCTAssertTrue(FileManager.default.fileExists(atPath: kept))

            await leave()

            XCTAssertFalse(FileManager.default.fileExists(atPath: kept))
        }
    }

    func testPerfilWithoutNetworkShowsTheKeptProfileAndSaysFromWhen() async throws {
        let kept = try example(UserProfile.self, "users/me.student.json")
        cache.account("user-a").save(kept, as: "profile")
        let app = app(store: MemorySessionStore(session: Session(student, issuedAt: Date())))

        await app.workspace?.reloadProfile()

        XCTAssertEqual(app.workspace?.profile, .loaded(kept))
        XCTAssertNotNil(app.workspace?.profileSavedAt)
    }
}
