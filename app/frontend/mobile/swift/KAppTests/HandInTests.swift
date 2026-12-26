import XCTest
@testable import KApp

@MainActor
final class HandInDataTests: XCTestCase {
    private func service(status: Int, body: String = "{}", headers: [String: String]? = nil) -> RemoteLostFoundService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = status
        RecordingURLProtocol.body = Data(body.utf8)
        RecordingURLProtocol.headers = headers
        return RemoteLostFoundService(client: APIClient(environment: .mock, urlSession: URLSession(configuration: configuration)))
    }

    override func tearDown() { RecordingURLProtocol.headers = nil }

    private let item = #"{"id":"4c7e","status":"IN_STORAGE","categoryCode":"KEYS","categoryName":"Llaves","place":{"buildingCode":"EC","buildingName":"Edificio Central","floorCode":"P2","floorName":"Piso 2"},"foundOn":"2026-12-22","handedInAt":"2026-12-22T19:41:07Z"}"#
    private let request = HandInRequest(handInCode: "K7QM2XRP", categoryCode: "KEYS", description: "Llavero azul", place: PlaceRequest(buildingCode: "EC", floorCode: "P2"), foundAt: "2026-12-22T14:35:00-05:00")

    func testAHandInIsAPostOfTheFormAndTheObjectIsInStorageOnA201() async throws {
        let handedIn = try await service(status: 201, body: item).handIn(request)
        XCTAssertEqual(handedIn.state, .inStorage)
        let sent = try XCTUnwrap(RecordingURLProtocol.requests.first)
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.url?.path, "/api/lost-and-found/items")
    }

    func testTheCodes403IsOneProblemAndTheOtherRefusalsKeepTheirOwn() async {
        let cases: [(Int, [String: String]?, LostFoundProblem)] = [
            (403, nil, .codeRejected), (429, ["Retry-After": "540"], .throttled(retryAfterSeconds: 540)), (503, ["Retry-After": "5"], .busy(retryAfterSeconds: 5)),
        ]
        for (status, headers, expected) in cases {
            do { _ = try await service(status: status, headers: headers).handIn(request); XCTFail("\(status)") }
            catch { XCTAssertEqual(error as? LostFoundProblem, expected, "\(status)") }
        }
    }

    func testA400NamesItsField() async {
        let body = #"{"message":"La descripción es muy corta.","details":[{"field":"description","issue":"size"}]}"#
        do { _ = try await service(status: 400, body: body).handIn(request); XCTFail() }
        catch { XCTAssertEqual(error as? LostFoundProblem, .invalid(field: "description", message: "La descripción es muy corta.")) }
    }

    func testMyHandInsIsAListAndItsFailureIsNotAnEmptyList() async throws {
        let page = try await service(status: 200, body: #"{"items":[\#(item)],"nextCursor":null}"#).myHandIns(cursor: nil, limit: 20)
        XCTAssertEqual(page.items.map(\.id), ["4c7e"])
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/lost-and-found/me/handed-in")
        do { _ = try await service(status: 404).myHandIns(cursor: nil, limit: 20); XCTFail() }
        catch { XCTAssertEqual(error as? LostFoundProblem, .unavailable) }
    }
}

@MainActor
final class HandInModelTests: XCTestCase {
    private final class Service: LostFoundService, @unchecked Sendable {
        var handInAnswer: Result<HandedInItem, LostFoundProblem> = .failure(.offline)
        var lists: [Result<[HandedInItem], LostFoundProblem>] = [.success([])]
        private(set) var handInCalls = 0
        private var reads = 0
        func categories() async throws -> [LostCategory] { [] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func handIn(_ request: HandInRequest) async throws -> HandedInItem { handInCalls += 1; return try handInAnswer.get() }
        func myHandIns(cursor: String?, limit: Int) async throws -> HandedInPage {
            let index = reads
            reads += 1
            return HandedInPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
    }

    private static let place = LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: nil, floorName: nil, spaceCode: nil, spaceName: nil)
    private func handedIn(_ id: String) -> HandedInItem {
        HandedInItem(id: id, status: "IN_STORAGE", categoryCode: "KEYS", categoryName: "Llaves", place: Self.place, foundOn: "2026-12-22", handedInAt: "2026-12-22T19:41:07Z")
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func form(_ change: (inout HandInForm) -> Void = { _ in }) -> HandInForm {
        var form = HandInForm(code: "k7qm 2xrp", categoryCode: "KEYS", description: "Llavero azul con tres llaves", buildingCode: "EC", floorCode: "P2", foundAt: now.addingTimeInterval(-3600))
        change(&form)
        return form
    }

    func testEveryFieldIsCheckedBeforeAnythingIsSentAndTheCodeIsNormalized() async {
        XCTAssertTrue(form().issues(now: now).isEmpty)
        XCTAssertEqual(form().normalizedCode, "K7QM2XRP")
        let bad = HandInForm(code: "K7QM2XR0", categoryCode: nil, description: "no", buildingCode: nil, foundAt: now.addingTimeInterval(60))
        XCTAssertEqual(bad.issues(now: now), [.category: .categoryMissing, .description: .descriptionShort, .place: .placeMissing, .foundAt: .foundInTheFuture, .code: .codeShape])
        XCTAssertEqual(form { $0.foundAt = now.addingTimeInterval(-31 * 24 * 3600) }.issues(now: now), [.foundAt: .foundTooLongAgo])
        XCTAssertEqual(form { $0.floorCode = nil; $0.spaceCode = "A" }.issues(now: now), [.place: .placeMissing], "a space needs its floor")
        XCTAssertEqual(form { $0.description = String(repeating: "😀", count: 151) }.issues(now: now), [.description: .descriptionLong], "UTF-16 units, as the service counts")
        let service = Service()
        let model = HandInModel(service: service)
        await model.send(bad, now: now)
        XCTAssertEqual(service.handInCalls, 0)
    }

    func testFormsThatMeetTheContractAreSentWithTheCampusOffset() {
        XCTAssertEqual(form().request().foundAt, "2027-01-15T02:00:00-05:00")
        XCTAssertEqual(form().request().handInCode, "K7QM2XRP")
    }

    func testIfTheHandInsCannotBeReadBeforeSendingNothingIsSent() async {
        let service = Service()
        service.lists = [.failure(.offline)]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .editing(problem: .offline))
        XCTAssertEqual(service.handInCalls, 0)
    }

    func testALostAnswerIsConfirmedByANewIdAndNeverAssumed() async {
        let arrived = Service()
        arrived.lists = [.success([handedIn("old")]), .success([handedIn("new"), handedIn("old")])]
        let model = HandInModel(service: arrived)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .sent)

        let missing = Service()
        missing.lists = [.success([handedIn("old")]), .success([handedIn("old")])]
        let again = HandInModel(service: missing)
        await again.send(form(), now: now)
        XCTAssertEqual(again.state, .notSent, "the list was read and it is not there: now it may be sent again")

        let unknown = Service()
        unknown.lists = [.success([]), .failure(.offline)]
        let nobodyKnows = HandInModel(service: unknown)
        await nobodyKnows.send(form(), now: now)
        XCTAssertEqual(nobodyKnows.state, .unsure)
    }

    func testNothingIsSentFromUnsureAndRecheckNeverSends() async {
        let service = Service()
        service.lists = [.success([]), .failure(.offline), .failure(.offline), .success([handedIn("new")])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .unsure)
        XCTAssertEqual(service.handInCalls, 1)
        await model.send(form(), now: now)
        XCTAssertEqual(service.handInCalls, 1, "unsure does not send again")
        await model.recheck()
        XCTAssertEqual(model.state, .unsure, "still cannot read")
        await model.recheck()
        XCTAssertEqual(model.state, .sent)
        XCTAssertEqual(service.handInCalls, 1, "recheck never posts")
    }

    func testRecheckCanEndInNotSent() async {
        let service = Service()
        service.lists = [.success([]), .failure(.offline), .success([])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        await model.recheck()
        XCTAssertEqual(model.state, .notSent)
        XCTAssertEqual(service.handInCalls, 1)
    }

    func testAfterNotSentAResendThatIsRefusedBecauseTheCodeWasSpentIsSentWhenTheObjectArrivedLate() async {
        let service = Service()
        // First attempt: lost, and not there. Resend: the object is now there (it arrived late) and the code is refused.
        service.lists = [.success([]), .success([]), .success([]), .success([handedIn("late")])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .notSent)
        service.handInAnswer = .failure(.codeRejected)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .sent, "a new id against the first attempt's ids: it is registered")
        XCTAssertEqual(service.handInCalls, 2)
    }

    func testAfterNotSentAResendRefusedWithNoNewIdIsTheCodesRefusalAndUnreadableIsUnsure() async {
        let service = Service()
        service.lists = [.success([]), .success([]), .success([]), .success([])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        service.handInAnswer = .failure(.codeRejected)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .editing(issues: [.code: .codeRejected], problem: nil))

        let broken = Service()
        broken.lists = [.success([]), .success([]), .success([]), .failure(.offline)]
        let other = HandInModel(service: broken)
        await other.send(form(), now: now)
        broken.handInAnswer = .failure(.codeRejected)
        await other.send(form(), now: now)
        XCTAssertEqual(other.state, .unsure)
    }

    func testTheReadBeforeAResendThatAlreadyShowsTheNewIdIsSentWithoutAPost() async {
        let service = Service()
        service.lists = [.success([]), .success([]), .success([handedIn("late")])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .notSent)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .sent)
        XCTAssertEqual(service.handInCalls, 1, "no second POST")
    }

    func testAnotherObjectForgetsTheEarlierAttemptAndAPlain403KeepsItsMessageWithoutAnExtraRead() async {
        let service = Service()
        service.lists = [.success([]), .success([]), .success([handedIn("other")])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .notSent)
        // Another object: the ids of the first attempt are forgotten, so "other" in the read before is just what is there.
        service.handInAnswer = .failure(.codeRejected)
        await model.send(form { $0.description = "Un paraguas negro" }, now: now)
        XCTAssertEqual(model.state, .editing(issues: [.code: .codeRejected], problem: nil))

        let plain = Service()
        plain.handInAnswer = .failure(.codeRejected)
        plain.lists = [.success([])]
        let fresh = HandInModel(service: plain)
        await fresh.send(form(), now: now)
        XCTAssertEqual(fresh.state, .editing(issues: [.code: .codeRejected], problem: nil))
    }

    func testTheFormUsesTheAppsClockSoTheDemoMonthIsNotTooOld() async {
        let service = Service()
        service.handInAnswer = .success(handedIn("new"))
        let model = HandInModel(service: service)
        AppClock.offset = -100 * 24 * 3600
        defer { AppClock.offset = 0 }
        let demoNow = AppClock.now()
        await model.send(form { $0.foundAt = demoNow.addingTimeInterval(-3600) })
        XCTAssertEqual(model.state, .sent, "a date of the demo is an hour ago, not a hundred days ago")
    }

    func testTheCodes403IsOneMessageUnderTheCode() async {
        let service = Service()
        service.handInAnswer = .failure(.codeRejected)
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .editing(issues: [.code: .codeRejected], problem: nil))
    }

    func testA400GoesUnderTheFieldItNames() async {
        let service = Service()
        service.handInAnswer = .failure(.invalid(field: "place.floorCode", message: "Ese piso no existe."))
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .editing(issues: [.place: .server("Ese piso no existe.")], problem: nil))
    }

    func testTheWaitOfA429CountsDownAndIsAnnouncedOnce() async {
        final class Clock { var now: UInt64 = 1_000 }
        let clock = Clock(), service = Service()
        service.handInAnswer = .failure(.throttled(retryAfterSeconds: 90))
        let model = HandInModel(service: service, nanos: { clock.now })
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .waiting)
        XCTAssertEqual(model.announcedWait, 90)
        // While waiting nothing is sent, not even a right code.
        await model.send(form(), now: now)
        XCTAssertEqual(service.handInCalls, 1)
        clock.now += 30_000_000_000
        model.tick()
        XCTAssertEqual(model.waitSeconds, 60)
        XCTAssertEqual(model.announcedWait, 90, "the announced wait does not change with the ticks")
        clock.now += 61_000_000_000
        model.tick()
        XCTAssertEqual(model.state, .editing())
    }

    func testASecondTapWhileOneSendRunsIsIgnoredAndASentFormStaysSent() async {
        let service = Service()
        service.handInAnswer = .success(handedIn("new"))
        service.lists = [.success([])]
        let model = HandInModel(service: service)
        await model.send(form(), now: now)
        XCTAssertEqual(model.state, .sent)
        await model.send(form(), now: now)
        XCTAssertEqual(service.handInCalls, 1)
    }
}

@MainActor
final class HandedInModelTests: XCTestCase {
    private final class Service: LostFoundService, @unchecked Sendable {
        var lists: [Result<[HandedInItem], LostFoundProblem>]
        private var reads = 0
        init(_ lists: [Result<[HandedInItem], LostFoundProblem>]) { self.lists = lists }
        func categories() async throws -> [LostCategory] { [] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func myHandIns(cursor: String?, limit: Int) async throws -> HandedInPage {
            let index = reads
            reads += 1
            return HandedInPage(items: try lists[min(index, lists.count - 1)].get(), nextCursor: nil)
        }
    }

    private func item(_ id: String) -> HandedInItem {
        HandedInItem(id: id, status: "RESERVED", categoryCode: "KEYS", categoryName: "Llaves", place: LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: nil, floorName: nil, spaceCode: nil, spaceName: nil), foundOn: "2026-12-22", handedInAt: "2026-12-22T19:41:07Z")
    }

    func testAFailedReadIsNeverAnEmptyListAndAFailedRefreshKeepsWhatWasShown() async {
        let model = HandedInModel(service: Service([.failure(.offline)]))
        await model.load()
        XCTAssertEqual(model.listing, .failed(.offline))

        let service = Service([.success([item("a")]), .failure(.offline)])
        let kept = HandedInModel(service: service)
        await kept.load()
        await kept.load()
        guard case .loaded(let items, _, _, _, let stale) = kept.listing else { return XCTFail("\(kept.listing)") }
        XCTAssertEqual(items.map(\.id), ["a"])
        XCTAssertEqual(stale, .offline)
    }

    func testAnEmptyListIsOnlyA200WithNothing() async {
        let model = HandedInModel(service: Service([.success([])]))
        await model.load()
        guard case .loaded(let items, _, _, _, _) = model.listing else { return XCTFail() }
        XCTAssertTrue(items.isEmpty)
        XCTAssertEqual(item("a").state, .reserved)
    }
}
