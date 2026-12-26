import XCTest
@testable import KApp

/// The data layer of lost and found (#380 PR 1): what each status of the contract becomes, what the
/// requests carry, and that a failure is never read as an empty list.
@MainActor
final class LostFoundDataTests: XCTestCase {

    private func service(status: Int = 200, body: String = "{}", headers: [String: String]? = nil) -> RemoteLostFoundService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = status
        RecordingURLProtocol.body = Data(body.utf8)
        RecordingURLProtocol.headers = headers
        return RemoteLostFoundService(client: APIClient(environment: .mock, urlSession: URLSession(configuration: configuration)))
    }

    override func tearDown() { RecordingURLProtocol.headers = nil }

    private let page = """
    {"items":[{"id":"4c7e2a90-5b13-4d68-8f0a-1e9d3b6c7a25","categoryCode":"KEYS","categoryName":"Llaves",
    "place":{"buildingCode":"EC","buildingName":"Edificio Central","floorCode":"P2","floorName":"Piso 2","spaceCode":null,"spaceName":null},
    "foundOn":"2026-12-22","description":"never read"}],"nextCursor":"abc"}
    """

    // MARK: what the requests carry

    func testTheListAsksForItsFilterAndSendsTheCursorBackAsItCame() async throws {
        let answer = try await service(body: page).items(filter: ItemFilter(categoryCode: "KEYS", buildingCode: "EC"), cursor: "eyJ0IjoiMiJ9", limit: 20)
        XCTAssertEqual(answer.nextCursor, "abc")
        let url = try XCTUnwrap(RecordingURLProtocol.requests.first?.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(url.path, "/api/lost-and-found/items")
        XCTAssertEqual(items.first { $0.name == "categoryCode" }?.value, "KEYS")
        XCTAssertEqual(items.first { $0.name == "buildingCode" }?.value, "EC")
        XCTAssertEqual(items.first { $0.name == "cursor" }?.value, "eyJ0IjoiMiJ9")
        XCTAssertEqual(items.first { $0.name == "limit" }?.value, "20")
    }

    func testNoFilterAndNoCursorSendNeither() async throws {
        _ = try await service(body: page).items(filter: ItemFilter(), cursor: nil, limit: 20)
        let names = URLComponents(url: try XCTUnwrap(RecordingURLProtocol.requests.first?.url), resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? []
        XCTAssertEqual(names, ["limit"])
    }

    func testTheCategoriesAreOneGetAndKeepWhatTheApiSent() async throws {
        let list = try await service(body: #"{"items":[{"code":"KEYS","name":"Llaves","photoAllowed":true},{"code":"NEW_ONE","name":"Algo nuevo","photoAllowed":false}]}"#).categories()
        XCTAssertEqual(list.map(\.code), ["KEYS", "NEW_ONE"])
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/lost-and-found/categories")
    }

    func testAnObjectShowsItsPlaceByNamesAndNothingElse() async throws {
        let item = try await service(body: page).items(filter: ItemFilter(), cursor: nil, limit: 20).items[0]
        XCTAssertEqual(item.place.text, "Edificio Central · Piso 2")
        XCTAssertEqual(item.categoryName, "Llaves")
    }

    // MARK: a failure is never an empty list

    private func problem(status: Int, headers: [String: String]? = nil, body: String = "{}") async -> LostFoundProblem? {
        do {
            _ = try await service(status: status, body: body, headers: headers).items(filter: ItemFilter(), cursor: nil, limit: 20)
            return nil
        } catch { return error as? LostFoundProblem }
    }

    func testAServiceThatDoesNotAnswerIsNeverAnEmptyList() async {
        for status in [502, 504, 503, 404] {
            let found = await problem(status: status)
            XCTAssertEqual(found, .unavailable, "\(status) with nothing behind the route")
        }
    }

    func testTheServicesOwn503SaysWhenToComeBack() async {
        let found = await problem(status: 503, headers: ["Retry-After": "30"])
        XCTAssertEqual(found, .busy(retryAfterSeconds: 30))
    }

    func testAnAnswerThatCannotBeReadIsAFailureNotAnEmptyList() async {
        let found = await problem(status: 200, body: "not json")
        XCTAssertEqual(found, .failed)
    }

    func testNoConnectionIsOffline() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = []
        let remote = RemoteLostFoundService(client: APIClient(environment: APIEnvironment(name: "dead", baseURL: URL(string: "http://127.0.0.1:9")!), urlSession: URLSession(configuration: configuration)))
        do {
            _ = try await remote.items(filter: ItemFilter(), cursor: nil, limit: 20)
            XCTFail("nothing listens there")
        } catch { XCTAssertEqual(error as? LostFoundProblem, .offline) }
    }

    // MARK: every status of the contract

    func testEveryStatusOfTheContractHasItsOwnProblem() {
        func of(_ status: Int, retry: String? = nil, body: String? = nil, code: Bool = false) -> LostFoundProblem {
            .of(status: status, retryAfter: retry, body: body.map { Data($0.utf8) }, codeRefusal: code)
        }
        XCTAssertEqual(of(401), .signedOut)
        XCTAssertEqual(of(403), .forbidden)
        XCTAssertEqual(of(403, code: true), .codeRejected, "wrong, expired and used are one answer")
        XCTAssertEqual(of(404), .notFound)
        XCTAssertEqual(of(409), .conflict)
        XCTAssertEqual(of(429, retry: "120"), .throttled(retryAfterSeconds: 120))
        XCTAssertEqual(of(429, retry: "soon"), .throttled(retryAfterSeconds: nil))
        XCTAssertEqual(of(503, retry: "-5"), .unavailable, "a header that is not a wait is no wait")
        XCTAssertEqual(of(500), .failed)
        XCTAssertEqual(of(400, body: #"{"message":"El edificio no existe","details":[{"field":"place.buildingCode","issue":"unknown"}]}"#),
                       .invalid(field: "place.buildingCode", message: "El edificio no existe"))
        XCTAssertEqual(of(400, body: "no json"), .invalid(field: nil, message: nil))
    }

    func testOnlyAnAnswerThatMayHaveBeenAppliedIsUnknown() {
        XCTAssertTrue(LostFoundProblem.offline.outcomeUnknown)
        XCTAssertTrue(LostFoundProblem.unavailable.outcomeUnknown)
        XCTAssertTrue(LostFoundProblem.failed.outcomeUnknown)
        XCTAssertFalse(LostFoundProblem.busy(retryAfterSeconds: 5).outcomeUnknown)
        XCTAssertFalse(LostFoundProblem.throttled(retryAfterSeconds: 5).outcomeUnknown)
        XCTAssertFalse(LostFoundProblem.codeRejected.outcomeUnknown)
        XCTAssertFalse(LostFoundProblem.conflict.outcomeUnknown)
    }

    func testOnlyAStudentAProfessorAndStaffSeeIt() {
        XCTAssertTrue(canUseLostAndFound(.student) && canUseLostAndFound(.professor) && canUseLostAndFound(.staff))
        XCTAssertFalse(canUseLostAndFound(.unassigned))
        XCTAssertFalse(canUseLostAndFound(.guest))
        XCTAssertFalse(canUseLostAndFound(nil))
    }
}

/// The writes of #380 PR 2: the requests they send and what each status of the contract becomes.
@MainActor
final class LostFoundWriteTests: XCTestCase {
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

    private let created = """
    {"id":"b3e8","status":"PENDING","item":{"id":"4c7e","categoryCode":"KEYS","categoryName":"Llaves","place":{"buildingCode":"EC","buildingName":"Edificio Central"},"foundOn":"2026-12-22"},"createdAt":"2026-12-23T13:02:44Z","updatedAt":"2026-12-23T13:02:44Z"}
    """

    func testAClaimIsAPostOfItsDescriptionToTheObjectsPath() async throws {
        let claim = try await service(status: 201, body: created).claim(itemId: "4c7e", description: "Es mío, un llavero azul")
        XCTAssertEqual(claim.state, .pending)
        let request = try XCTUnwrap(RecordingURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/lost-and-found/items/4c7e/claims")
    }

    func testAnIdWithASlashNeverReachesThePath() async throws {
        _ = try? await service(status: 404).claim(itemId: "../users", description: "Es mío, un llavero azul")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/lost-and-found/items/%2E%2E%2Fusers/claims")
    }

    func testACancelIsAPostToTheClaimsPath() async throws {
        _ = try await service(status: 200, body: created.replacingOccurrences(of: "PENDING", with: "CANCELLED")).cancel(claimId: "b3e8")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/lost-and-found/me/claims/b3e8/cancel")
    }

    func testEveryRefusalOfAClaimIsItsOwnProblem() async {
        for (status, expected) in [(409, LostFoundProblem.conflict), (404, .notFound), (403, .forbidden), (429, .throttled(retryAfterSeconds: 30))] {
            do {
                _ = try await service(status: status, headers: status == 429 ? ["Retry-After": "30"] : nil).claim(itemId: "4c7e", description: "Es mío, un llavero azul")
                XCTFail("\(status) is a refusal")
            } catch { XCTAssertEqual(error as? LostFoundProblem, expected, "\(status)") }
        }
    }

    func testA400NamesItsFieldAndAnUnreadable201IsNotAnAssumption() async {
        do {
            _ = try await service(status: 400, body: #"{"message":"Describe un poco más","details":[{"field":"description","issue":"size"}]}"#).claim(itemId: "4c7e", description: "x")
            XCTFail("a 400")
        } catch { XCTAssertEqual(error as? LostFoundProblem, .invalid(field: "description", message: "Describe un poco más")) }
        do {
            _ = try await service(status: 201, body: "not json").claim(itemId: "4c7e", description: "Es mío, un llavero azul")
            XCTFail("unreadable")
        } catch { XCTAssertEqual(error as? LostFoundProblem, .failed, "unknown outcome: the screen reads the list") }
    }

    func testARejectedClaimShowsItsStatusAndNothingElse() async throws {
        let page = try await service(status: 200, body: #"{"items":[\#(created.replacingOccurrences(of: "PENDING", with: "REJECTED").replacingOccurrences(of: "}\n    ", with: "}"))],"nextCursor":null}"#).myClaims(cursor: nil, limit: 20)
        XCTAssertEqual(page.items.first?.state, .rejected)
        let names = Mirror(reflecting: try XCTUnwrap(page.items.first)).children.compactMap(\.label)
        XCTAssertEqual(Set(names), ["id", "status", "item", "createdAt", "updatedAt"], "no reason, no detail: there is no field for it")
    }
}
