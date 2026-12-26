import XCTest
@testable import KApp

/// The delivery code (#380, step 3): only after a 201, timed by the server's clock and counted with a
/// monotonic one, never printed, dropped when the screen leaves.
@MainActor
final class DeliveryDataTests: XCTestCase {
    private func service(status: Int, body: String, headers: [String: String]? = nil) -> RemoteLostFoundService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = status
        RecordingURLProtocol.body = Data(body.utf8)
        RecordingURLProtocol.headers = headers
        return RemoteLostFoundService(client: APIClient(environment: .mock, urlSession: URLSession(configuration: configuration)))
    }

    override func tearDown() { RecordingURLProtocol.headers = nil }

    private let body = #"{"code":"6BTH4WNC","expiresAt":"2026-12-23T17:15:00Z"}"#

    func testTheCodeIsAPostAndCarriesTheServersOwnClock() async throws {
        let issued = try await service(status: 201, body: body, headers: ["Date": "Wed, 23 Dec 2026 17:05:00 GMT"]).issueDeliveryCode(claimId: "c1")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.httpMethod, "POST")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/lost-and-found/me/claims/c1/delivery-code")
        XCTAssertEqual(issued.code, "6BTH4WNC")
        XCTAssertEqual(DeliveryWindow.leftOnArrival(expiresAt: issued.expiresAt, serverTime: issued.serverTime), 600)
    }

    func testOnlyA201IsACode() async {
        for status in [200, 202, 204] {
            do {
                _ = try await service(status: status, body: body).issueDeliveryCode(claimId: "c1")
                XCTFail("\(status) is not a code")
            } catch { XCTAssertEqual(error as? LostFoundProblem, .failed, "\(status)") }
        }
    }

    func testA409IsNoCodeAndAnUnreadable201IsNotAnAssumption() async {
        do { _ = try await service(status: 409, body: "{}").issueDeliveryCode(claimId: "c1"); XCTFail() }
        catch { XCTAssertEqual(error as? LostFoundProblem, .conflict) }
        do { _ = try await service(status: 201, body: "{}").issueDeliveryCode(claimId: "c1"); XCTFail() }
        catch { XCTAssertEqual(error as? LostFoundProblem, .failed) }
    }

    func testTheTimeLeftComesFromTheServersClockNeverThePhones() {
        let issued = LostFoundDates.iso("2026-12-23T17:15:00Z")
        XCTAssertEqual(DeliveryWindow.leftOnArrival(expiresAt: issued, serverTime: LostFoundDates.http("Wed, 23 Dec 2026 17:10:00 GMT")), 300)
        // Never negative, never more than the contract's ten minutes, and ten minutes when either clock is missing.
        XCTAssertEqual(DeliveryWindow.leftOnArrival(expiresAt: issued, serverTime: LostFoundDates.http("Wed, 23 Dec 2026 18:00:00 GMT")), 0)
        XCTAssertEqual(DeliveryWindow.leftOnArrival(expiresAt: issued, serverTime: LostFoundDates.http("Wed, 23 Dec 2026 12:00:00 GMT")), 600)
        XCTAssertEqual(DeliveryWindow.leftOnArrival(expiresAt: issued, serverTime: nil), 600)
        XCTAssertEqual(DeliveryWindow.leftOnArrival(expiresAt: nil, serverTime: issued), 600)
        XCTAssertNil(LostFoundDates.http("not a date"))
        XCTAssertNotNil(LostFoundDates.iso("2026-12-23T17:15:00.250Z"))
    }

    func testTheCodeIsNeverPrinted() {
        let issued = IssuedCode(code: "6BTH4WNC", expiresAt: nil, serverTime: nil)
        var dumped = ""
        dump(issued, to: &dumped)
        let texts = [String(describing: issued), String(reflecting: issued), "\(issued)", dumped, String(describing: DeliveryModel.State.shown(issued))]
        for text in texts { XCTAssertFalse(text.contains("6BTH4WNC"), text) }
    }
}

@MainActor
final class DeliveryModelTests: XCTestCase {
    private final class Service: LostFoundService, @unchecked Sendable {
        var answer: Result<IssuedCode, LostFoundProblem>
        var delay: Duration?
        private(set) var asked = 0
        init(_ answer: Result<IssuedCode, LostFoundProblem>) { self.answer = answer }
        func categories() async throws -> [LostCategory] { [] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func issueDeliveryCode(claimId: String) async throws -> IssuedCode {
            asked += 1
            if let delay { try await Task.sleep(for: delay) }
            return try answer.get()
        }
    }

    /// A clock the test moves by hand, in nanoseconds.
    private final class Clock { var now: UInt64 = 1_000; func advance(seconds: Double) { now += UInt64(seconds * 1e9) } }

    private func code(left: TimeInterval) -> IssuedCode {
        let server = Date(timeIntervalSince1970: 1_800_000_000)
        return IssuedCode(code: "6BTH4WNC", expiresAt: server.addingTimeInterval(left), serverTime: server)
    }

    private func model(_ service: Service, _ clock: Clock) -> DeliveryModel { DeliveryModel(service: service, nanos: { clock.now }) }

    func testTheCountdownTicksDownWithTheMonotonicClockAndTheCodeIsDroppedAtZero() async {
        let clock = Clock(), service = Service(.success(code(left: 90)))
        let model = model(service, clock)
        await model.request(claimId: "c1")
        XCTAssertEqual(model.state, .shown(code(left: 90)))
        XCTAssertEqual(model.seconds, 90)
        clock.advance(seconds: 30.4)
        model.tick()
        XCTAssertEqual(model.seconds, 60, "whole seconds, rounded up: never claims less than is left")
        clock.advance(seconds: 59)
        model.tick()
        XCTAssertEqual(model.seconds, 1)
        XCTAssertNotEqual(model.state, .expired)
        clock.advance(seconds: 2)
        model.tick()
        XCTAssertEqual(model.state, .expired)
    }

    func testAServerClockFarFromThePhonesDoesNotMatter() async {
        // The answer says 30 s are left whatever the phone's own date is.
        let clock = Clock()
        let model = model(Service(.success(code(left: 30))), clock)
        await model.request(claimId: "c1")
        XCTAssertEqual(model.seconds, 30)
    }

    func testLeavingDropsTheCodeAndAnAnswerInFlightNeverShowsOne() async throws {
        let clock = Clock(), service = Service(.success(code(left: 600)))
        let model = model(service, clock)
        await model.request(claimId: "c1")
        model.clear()
        XCTAssertEqual(model.state, .idle)

        service.delay = .milliseconds(150)
        let asking = Task { await model.request(claimId: "c1") }
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(model.state, .requesting)
        model.clear()
        await asking.value
        XCTAssertEqual(model.state, .idle, "a code that arrives after the screen left is not drawn")
    }

    func testAConflictIsNoCodeAndEveryOtherRefusalIsSaid() async {
        let clock = Clock()
        let conflict = model(Service(.failure(.conflict)), clock)
        await conflict.request(claimId: "c1")
        XCTAssertEqual(conflict.state, .notConfirmed)
        let offline = model(Service(.failure(.offline)), clock)
        await offline.request(claimId: "c1")
        XCTAssertEqual(offline.state, .refused(.offline))
        offline.clear()
        XCTAssertEqual(offline.state, .refused(.offline), "a refusal has no code to drop")
    }

    func testASecondTapWhileOneIsBeingAskedDoesNothing() async throws {
        let clock = Clock(), service = Service(.success(code(left: 600)))
        service.delay = .milliseconds(100)
        let model = model(service, clock)
        let first = Task { await model.request(claimId: "c1") }
        try await Task.sleep(for: .milliseconds(20))
        await model.request(claimId: "c1")
        await first.value
        XCTAssertEqual(service.asked, 1)
    }

    func testAskingAgainIssuesANewCode() async {
        let clock = Clock(), service = Service(.success(code(left: 600)))
        let model = model(service, clock)
        await model.request(claimId: "c1")
        await model.request(claimId: "c1")
        XCTAssertEqual(service.asked, 2)
    }
}
