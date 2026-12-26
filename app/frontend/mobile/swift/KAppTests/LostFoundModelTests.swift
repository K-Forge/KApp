import XCTest
@testable import KApp

@MainActor
final class LostFoundModelTests: XCTestCase {

    /// A service that answers each ask from a script, after a delay when one is set, and remembers what it was asked.
    private final class Scripted: LostFoundService {
        var pages: [String: Result<PublicItemPage, LostFoundProblem>] = [:]   // by "category|building|cursor"
        var delays: [String: Duration] = [:]
        var categoriesAnswer: Result<[LostCategory], LostFoundProblem> = .success([])
        private(set) var asked: [String] = []

        func categories() async throws -> [LostCategory] { try categoriesAnswer.get() }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage {
            let key = "\(filter.categoryCode ?? "-")|\(filter.buildingCode ?? "-")|\(cursor ?? "-")"
            asked.append(key)
            if let wait = delays[key] { try await Task.sleep(for: wait) }
            return try (pages[key] ?? .success(PublicItemPage(items: [], nextCursor: nil))).get()
        }
    }

    private struct NoMap: MapService {
        func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
        func buildings() async throws -> [Building] { [] }
        func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
        func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
        func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
        func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
    }

    private func item(_ id: String, _ category: String = "Llaves") -> PublicItem {
        PublicItem(id: id, categoryCode: "KEYS", categoryName: category, place: LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: nil, floorName: nil, spaceCode: nil, spaceName: nil), foundOn: "2026-12-22")
    }

    private func page(_ ids: [String], next: String? = nil) -> Result<PublicItemPage, LostFoundProblem> {
        .success(PublicItemPage(items: ids.map { item($0) }, nextCursor: next))
    }

    private func items(_ model: LostFoundModel) -> [String]? {
        if case .loaded(let all, _, _, _) = model.listing { return all.map(\.id) }
        return nil
    }

    // MARK: a failure is never an empty list

    func testAServiceThatDoesNotAnswerIsFailedNeverEmpty() async {
        let service = Scripted()
        service.pages["-|-|-"] = .failure(.unavailable)
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        XCTAssertEqual(model.listing, .failed(.unavailable))
        XCTAssertNil(items(model))
    }

    func testOnlyASuccessfulEmptyPageIsEmpty() async {
        let model = LostFoundModel(service: Scripted(), map: NoMap())
        await model.load()
        XCTAssertEqual(items(model), [])
    }

    // MARK: filters and cursor

    func testANewFilterStartsAgainWithoutTheOldCursor() async {
        let service = Scripted()
        service.pages["-|-|-"] = page(["a"], next: "c1")
        service.pages["KEYS|-|-"] = page(["k"])
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        await model.choose(category: "KEYS", building: nil)
        XCTAssertEqual(items(model), ["k"])
        XCTAssertEqual(service.asked, ["-|-|-", "KEYS|-|-"], "no cursor from the other filter")
    }

    func testTheCursorGoesBackAsItCameAndItemsAreNotDrawnTwice() async {
        let service = Scripted()
        service.pages["-|-|-"] = page(["a", "b"], next: "opaque==")
        service.pages["-|-|opaque=="] = page(["b", "c"])
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        await model.loadMore()
        XCTAssertEqual(items(model), ["a", "b", "c"])
        XCTAssertEqual(service.asked.last, "-|-|opaque==")
    }

    func testAPageThatCannotBeReadKeepsWhatWasShown() async {
        let service = Scripted()
        service.pages["-|-|-"] = page(["a"], next: "c1")
        service.pages["-|-|c1"] = .failure(.offline)
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        await model.loadMore()
        guard case .loaded(let all, let next, false, let problem) = model.listing else { return XCTFail("\(model.listing)") }
        XCTAssertEqual(all.map(\.id), ["a"])
        XCTAssertEqual(next, "c1", "and it can be tried again")
        XCTAssertEqual(problem, .offline)
    }

    // MARK: changing the filter while a read is under way

    func testTheOldAnswerNeverReplacesTheNewOne() async throws {
        let service = Scripted()
        service.pages["-|-|-"] = page(["old"])
        service.delays["-|-|-"] = .milliseconds(300)
        service.pages["KEYS|-|-"] = page(["new"])
        let model = LostFoundModel(service: service, map: NoMap())
        let first = Task { await model.load() }
        try await Task.sleep(for: .milliseconds(50))
        await model.choose(category: "KEYS", building: nil)
        await first.value
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(items(model), ["new"])
    }

    func testACancelledReadSaysNothingNotSinConexion() async throws {
        let service = Scripted()
        service.pages["-|-|-"] = .failure(.offline)
        service.delays["-|-|-"] = .milliseconds(200)
        service.pages["KEYS|-|-"] = page(["k"])
        let model = LostFoundModel(service: service, map: NoMap())
        let first = Task { await model.load() }
        try await Task.sleep(for: .milliseconds(30))
        await model.choose(category: "KEYS", building: nil)
        await first.value
        XCTAssertEqual(items(model), ["k"])
        XCTAssertNotEqual(model.listing, .failed(.offline))
    }

    // MARK: opening the screen again

    func testReopeningAfterAFailureReadsAgainAndShowsLoadingMeanwhile() async throws {
        let service = Scripted()
        service.pages["-|-|-"] = .failure(.offline)
        let model = LostFoundModel(service: service, map: NoMap())
        await model.start()
        XCTAssertEqual(model.listing, .failed(.offline))
        service.pages["-|-|-"] = page(["a"])
        service.delays["-|-|-"] = .milliseconds(150)
        let reopening = Task { await model.start() }
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(model.listing, .loading, "the old failure is not shown while it reads again")
        await reopening.value
        XCTAssertEqual(items(model), ["a"])
    }

    func testReopeningKeepsTheListWhileTheNewOneArrives() async throws {
        let service = Scripted()
        service.pages["-|-|-"] = page(["old"])
        let model = LostFoundModel(service: service, map: NoMap())
        await model.start()
        service.pages["-|-|-"] = page(["new"])
        service.delays["-|-|-"] = .milliseconds(150)
        let reopening = Task { await model.start() }
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(items(model), ["old"])
        await reopening.value
        XCTAssertEqual(items(model), ["new"])
        XCTAssertEqual(service.asked.count, 2, "it read again")
    }

    // MARK: a new filter is a new list; a refresh that fails keeps the old

    func testWhileTheNewFilterIsReadNothingOfTheOldOneIsShown() async throws {
        let service = Scripted()
        service.pages["-|-|-"] = page(["termo"])
        service.pages["KEYS|-|-"] = page(["llaves"])
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        service.delays["KEYS|-|-"] = .milliseconds(150)
        let changing = Task { await model.choose(category: "KEYS", building: nil) }
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(model.listing, .loading)
        await changing.value
        XCTAssertEqual(items(model), ["llaves"])
    }

    func testARefreshThatFailsKeepsWhatWasReadAndSaysSo() async {
        let service = Scripted()
        service.pages["-|-|-"] = page(["a"])
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        service.pages["-|-|-"] = .failure(.offline)
        await model.load()
        XCTAssertEqual(items(model), ["a"])
        XCTAssertEqual(model.staleProblem, .offline)
        service.pages["-|-|-"] = page(["b"])
        await model.load()
        XCTAssertNil(model.staleProblem)
        XCTAssertEqual(items(model), ["b"])
    }

    func testAnEmptyListThatCannotBeRefreshedIsAFailureNotNoObjects() async {
        let service = Scripted()
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        XCTAssertEqual(items(model), [])
        service.pages["-|-|-"] = .failure(.offline)
        await model.load()
        XCTAssertEqual(model.listing, .failed(.offline), "not knowing is not empty")
    }

    func testAMoreInFlightWhenARefreshFailsCanBeAskedAgain() async throws {
        let service = Scripted()
        service.pages["-|-|-"] = page(["a"], next: "c1")
        service.pages["-|-|c1"] = page(["b"])
        service.delays["-|-|c1"] = .milliseconds(200)
        let model = LostFoundModel(service: service, map: NoMap())
        await model.load()
        let more = Task { await model.loadMore() }
        try await Task.sleep(for: .milliseconds(40))
        service.pages["-|-|-"] = .failure(.offline)
        await model.load()
        await more.value
        guard case .loaded(let all, let next, let loading, _) = model.listing else { return XCTFail("\(model.listing)") }
        XCTAssertEqual(all.map(\.id), ["a"])
        XCTAssertEqual(next, "c1")
        XCTAssertFalse(loading, "no 'Leyendo más objetos…' forever")
        service.delays["-|-|c1"] = nil
        await model.loadMore()
        XCTAssertEqual(items(model), ["a", "b"])
    }

    func testARefusalOfTheAccountReplacesTheList() async {
        for refusal in [LostFoundProblem.forbidden, .signedOut] {
            let service = Scripted()
            service.pages["-|-|-"] = page(["a"])
            let model = LostFoundModel(service: service, map: NoMap())
            await model.load()
            service.pages["-|-|-"] = .failure(refusal)
            await model.load()
            XCTAssertEqual(model.listing, .failed(refusal))
            XCTAssertNil(model.staleProblem)
        }
    }

    // MARK: words

    func testTheEmptyWordingFollowsWhatWasAsked() async {
        let service = Scripted()
        service.categoriesAnswer = .success([LostCategory(code: "KEYS", name: "Llaves", photoAllowed: true)])
        let model = LostFoundModel(service: service, map: NoMap())
        await model.loadOptions()
        XCTAssertEqual(model.emptyTitle, "No hay objetos por reclamar")
        await model.choose(category: "KEYS", building: nil)
        XCTAssertEqual(model.emptyTitle, "No hay objetos de «Llaves» por reclamar")
        await model.choose(category: nil, building: "EC")
        XCTAssertEqual(model.emptyTitle, "No hay objetos por reclamar encontrados en EC", "the building's name comes from the map; its code until then")
        await model.choose(category: "KEYS", building: "EC")
        XCTAssertEqual(model.emptyTitle, "No hay objetos de «Llaves» por reclamar encontrados en EC")
    }

    func testTheWaitIsSaidInTheUnitAPersonCountsIn() {
        XCTAssertEqual(LostFoundProblem.wait(1), "1 segundo")
        XCTAssertEqual(LostFoundProblem.wait(30), "30 segundos")
        XCTAssertEqual(LostFoundProblem.wait(60), "60 segundos")
        XCTAssertEqual(LostFoundProblem.wait(61), "2 minutos")
        XCTAssertEqual(LostFoundProblem.wait(120), "2 minutos")
        XCTAssertEqual(LostFoundProblem.busy(retryAfterSeconds: 1).listMessage, "Objetos perdidos está ocupado. Inténtalo de nuevo en 1 segundo.")
    }

    func testTheDayIsWrittenInSpanishOrShownAsSent() {
        XCTAssertEqual(LostFoundText.foundOn("2026-12-22"), "22 de dic.")
        XCTAssertEqual(LostFoundText.foundOn("ayer"), "ayer")
    }

    // MARK: a refused token and no renewal is one request

    @MainActor private final class NoRenewal: AccessTokenProvider {
        func accessToken() async -> String? { "old" }
        func renewAfterRejection(_ rejected: String) async -> String? { nil }
    }

    func testAnUnrenewableTokenIsOneRequestAndSignedOut() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = 401
        RecordingURLProtocol.body = Data("{}".utf8)
        let client = APIClient(environment: .mock, urlSession: URLSession(configuration: configuration))
        let tokens = NoRenewal()
        client.tokens = tokens
        do {
            _ = try await RemoteLostFoundService(client: client).items(filter: ItemFilter(), cursor: nil, limit: 20)
            XCTFail("a 401 is a problem")
        } catch {
            XCTAssertEqual(error as? LostFoundProblem, .signedOut)
        }
        XCTAssertEqual(RecordingURLProtocol.requests.count, 1)
    }
}
