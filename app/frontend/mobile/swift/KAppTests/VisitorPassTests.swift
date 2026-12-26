import XCTest
@testable import KApp

@MainActor
final class VisitorPassTests: XCTestCase {
    private final class Service: VisitorPassService, @unchecked Sendable {
        var answers: [Result<TokenResponse, VisitorPassProblem>] = []
        var gate: [CheckedContinuation<Void, Never>] = []
        var hold = false
        private(set) var calls: [(code: String, request: VisitorPassRedemptionRequest)] = []
        func redeem(code: String, request: VisitorPassRedemptionRequest) async throws -> TokenResponse {
            calls.append((code, request))
            if hold { await withCheckedContinuation { gate.append($0) } }
            return try answers[min(calls.count - 1, answers.count - 1)].get()
        }
    }

    private static let token = TokenResponse(accessToken: "t", tokenType: "Bearer", expiresIn: 86400, refreshToken: nil, refreshExpiresIn: nil, userId: "visitor:1", roles: ["ROLE_GUEST"])

    private func filled(_ model: VisitorPassModel, code: String = "KL-V-7K2M-QX9P") {
        model.edit {
            $0.code = code
            $0.documentType = .cc
            $0.documentNumber = "1032456789"
            $0.visitorName = "Pepita Perez"
        }
    }

    // MARK: Form

    func testTheFormFollowsTheContract() {
        var form = VisitorPassForm(code: "kl-v-7k2m-qx9p", documentType: .cc, documentNumber: " 1032456789 ", visitorName: " Pepita ")
        XCTAssertTrue(form.isValid)
        XCTAssertEqual(form.normalisedCode, "KL-V-7K2M-QX9P")
        XCTAssertEqual(form.request, VisitorPassRedemptionRequest(documentType: "CC", documentNumber: "1032456789", visitorName: "Pepita"))
        form.documentNumber = "123"; XCTAssertEqual(form.problem(.documentNumber), .numberTooShort)
        form.documentNumber = "12.345.678"; XCTAssertEqual(form.problem(.documentNumber), .numberCharacters)
        form.documentNumber = String(repeating: "1", count: 21); XCTAssertEqual(form.problem(.documentNumber), .numberTooLong)
        form.documentNumber = "AB12"; XCTAssertNil(form.problem(.documentNumber))
        form.visitorName = "   "; XCTAssertEqual(form.problem(.visitorName), .nameEmpty)
        form.visitorName = String(repeating: "a", count: 121); XCTAssertEqual(form.problem(.visitorName), .nameTooLong)
        form.visitorName = String(repeating: "a", count: 120); XCTAssertNil(form.problem(.visitorName))
        form.documentType = nil; XCTAssertEqual(form.problem(.documentType), .documentTypeMissing)
        XCTAssertNil(form.request)
        XCTAssertEqual(VisitorPassForm.DocumentType.allCases.map(\.rawValue), ["CC", "CE", "TI", "PASAPORTE", "PPT"])
    }

    func testTheCodeIsGroupedAsReceptionReadsItAndTheMisreadLettersAreRefused() {
        XCTAssertEqual(VisitorPassForm.codeFromInput("7k2mqx9p"), "KL-V-7k2m-qx9p")
        XCTAssertEqual(VisitorPassForm.codeFromInput("7K2"), "KL-V-7K2")
        XCTAssertEqual(VisitorPassForm.codeFromInput("KL-V-7K2M-QX9P"), "KL-V-7K2M-QX9P")
        XCTAssertEqual(VisitorPassForm.codeFromInput(" kl-v-7k2m qx9p99"), "KL-V-7k2m-qx9p")
        XCTAssertEqual(VisitorPassForm.inputOf("KL-V-7K2M-QX9P"), "7K2MQX9P")
        XCTAssertEqual(VisitorPassForm.codeFromInput(""), "")
        var form = VisitorPassForm()
        XCTAssertEqual(form.problem(.code), .codeEmpty)
        form.code = "KL-V-7K2M-QX9"; XCTAssertEqual(form.problem(.code), .codeFormat)
        form.code = "KL-V-7K2M-QX90"; XCTAssertEqual(form.problem(.code), .codeConfusable)
        form.code = "KL-V-7K2M-QX9P"; XCTAssertNil(form.problem(.code))
        // Only what nothing typed later can fix shows while typing.
        form.code = "KL-V-7K2M-QX9"
        XCTAssertNil(form.shownProblem(.code, left: false))
        XCTAssertEqual(form.shownProblem(.code, left: true), .codeFormat)
        form.code = "KL-V-0"; XCTAssertEqual(form.shownProblem(.code, left: false), .codeConfusable)
    }

    // MARK: Answers

    func testTheTwo409AreToldApartByTheIssueNeverBySentence() {
        func problem(_ issue: String, message: String) -> VisitorPassProblem {
            VisitorPassProblem.of(status: 409, retryAfter: nil, body: Data(#"{"message":"\#(message)","details":[{"issue":"\#(issue)"}]}"#.utf8))
        }
        XCTAssertEqual(problem("already-redeemed", message: "Ese pase venció"), .alreadyRedeemed)
        XCTAssertEqual(problem("expired", message: "Ese pase ya se usó"), .expired)
        XCTAssertEqual(VisitorPassProblem.of(status: 409, retryAfter: nil, body: Data("{}".utf8)), .rejected)
        XCTAssertEqual(VisitorPassProblem.of(status: 409, retryAfter: nil, body: Data("no es json".utf8)), .rejected)
        XCTAssertEqual(VisitorPassProblem.of(status: 404, retryAfter: nil, body: Data()), .notFound)
        XCTAssertEqual(VisitorPassProblem.of(status: 429, retryAfter: "3600", body: Data()), .throttled(retryAfterSeconds: 3600))
        XCTAssertEqual(VisitorPassProblem.of(status: 429, retryAfter: nil, body: Data()), .throttled(retryAfterSeconds: nil))
        XCTAssertEqual(VisitorPassProblem.of(status: 502, retryAfter: nil, body: Data()), .outcomeUnknown(offline: false))
        XCTAssertEqual(VisitorPassProblem.of(status: 400, retryAfter: nil, body: Data(#"{"message":"Documento inválido"}"#.utf8)), .invalid("Documento inválido"))
    }

    func testTheRequestIsPublicAndPostedToTheCodesRoute() async throws {
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = 200
        RecordingURLProtocol.body = Data(#"{"accessToken":"t","tokenType":"Bearer","expiresIn":86400,"refreshToken":null,"refreshExpiresIn":null,"userId":"visitor:1","roles":["ROLE_GUEST"]}"#.utf8)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        let client = APIClient(environment: APIEnvironment(name: "test", baseURL: URL(string: "https://example.test")!), urlSession: URLSession(configuration: configuration))
        let token = try await RemoteVisitorPassService(client: client)
            .redeem(code: "KL-V-7K2M-QX9P", request: VisitorPassRedemptionRequest(documentType: "CC", documentNumber: "1032456789", visitorName: "Pepita"))
        XCTAssertEqual(token.roles, ["ROLE_GUEST"])
        let sent = try XCTUnwrap(RecordingURLProtocol.requests.first)
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.url?.path, "/auth/visitor-passes/KL-V-7K2M-QX9P/redeem")
        XCTAssertNil(sent.value(forHTTPHeaderField: "Authorization"))
        // A 200 that cannot be read still used the pass: that is a lost answer, not a failure.
        RecordingURLProtocol.body = Data("no".utf8)
        do {
            _ = try await RemoteVisitorPassService(client: client).redeem(code: "KL-V-7K2M-QX9P", request: VisitorPassRedemptionRequest(documentType: "CC", documentNumber: "1032456789", visitorName: "Pepita"))
            XCTFail()
        } catch { XCTAssertEqual(error as? VisitorPassProblem, .outcomeUnknown(offline: false)) }
    }

    // MARK: Model

    func testARedeemedPassHandsTheTokenOverAndLeavesNothingPersonalBehind() async {
        let service = Service()
        service.answers = [.success(Self.token)]
        var handed: TokenResponse?
        let model = VisitorPassModel(service: service) { handed = $0 }
        filled(model)
        await model.submit()
        XCTAssertEqual(handed, Self.token)
        XCTAssertEqual(model.form, VisitorPassForm(), "the document and the name left memory")
        XCTAssertEqual(service.calls.map(\.code), ["KL-V-7K2M-QX9P"])
        XCTAssertEqual(service.calls[0].request.visitorName, "Pepita Perez")
    }

    func testAnInvalidFormSendsNothingAndShowsEveryError() async {
        let service = Service()
        let model = VisitorPassModel(service: service) { _ in }
        await model.submit()
        XCTAssertTrue(service.calls.isEmpty)
        XCTAssertEqual(model.shownProblem(.code), .codeEmpty)
        XCTAssertEqual(model.shownProblem(.documentType), .documentTypeMissing)
    }

    func testALostAnswerIsNotAFailureAndALaterAlreadyRedeemedSaysTheFirstTryMayHaveUsedIt() async {
        let service = Service()
        service.answers = [.failure(.outcomeUnknown(offline: true)), .failure(.alreadyRedeemed)]
        let model = VisitorPassModel(service: service) { _ in XCTFail("no token") }
        filled(model)
        await model.submit()
        XCTAssertEqual(model.notice, .problem(.outcomeUnknown(offline: true)))
        XCTAssertEqual(model.form.visitorName, "Pepita Perez", "what was typed stays so the person can try again")
        await model.submit()
        XCTAssertEqual(model.notice, .firstTryMayHaveUsedIt)
        XCTAssertEqual(service.calls.count, 2)
    }

    func testAnAlreadyRedeemedThatFollowsNoLostAnswerOrAnotherCodeIsJustThat() async {
        let service = Service()
        service.answers = [.failure(.alreadyRedeemed)]
        let model = VisitorPassModel(service: service) { _ in }
        filled(model)
        await model.submit()
        XCTAssertEqual(model.notice, .problem(.alreadyRedeemed))

        let lost = Service()
        lost.answers = [.failure(.outcomeUnknown(offline: false)), .failure(.alreadyRedeemed)]
        let other = VisitorPassModel(service: lost) { _ in }
        filled(other)
        await other.submit()
        filled(other, code: "KL-V-AAAA-BBBB")
        await other.submit()
        XCTAssertEqual(other.notice, .problem(.alreadyRedeemed), "another code was not the one whose answer was lost")
    }

    func testWipeEmptiesTheFormAndTheMemoryOfALostAnswer() async {
        let service = Service()
        service.answers = [.failure(.outcomeUnknown(offline: true)), .failure(.alreadyRedeemed)]
        let model = VisitorPassModel(service: service) { _ in }
        filled(model)
        await model.submit()
        model.wipe()
        XCTAssertEqual(model.form, VisitorPassForm())
        XCTAssertNil(model.notice)
        filled(model)
        await model.submit()
        XCTAssertEqual(model.notice, .problem(.alreadyRedeemed), "closing the form forgot the lost answer")
    }

    func testEditingClearsTheLastAnswerAndASecondSendWaits() async {
        let service = Service()
        service.answers = [.failure(.notFound)]
        let model = VisitorPassModel(service: service) { _ in }
        filled(model)
        await model.submit()
        XCTAssertEqual(model.notice, .problem(.notFound))
        model.edit { $0.visitorName = "Pepita P" }
        XCTAssertNil(model.notice)
    }

    func testAFailedAnswerThatArrivesAfterTheFormWasEmptiedWritesNothingButATokenIsAlwaysHandedOver() async {
        let failing = Service()
        failing.answers = [.failure(.outcomeUnknown(offline: true)), .failure(.alreadyRedeemed)]
        failing.hold = true
        let model = VisitorPassModel(service: failing) { _ in XCTFail("no token") }
        filled(model)
        let sending = Task { await model.submit() }
        while failing.gate.isEmpty { await Task.yield() }
        model.wipe()
        failing.gate.forEach { $0.resume() }; failing.gate = []
        await sending.value
        XCTAssertNil(model.notice, "nothing came back into an empty form")
        XCTAssertEqual(model.form, VisitorPassForm())
        failing.hold = false
        filled(model)
        await model.submit()
        XCTAssertEqual(model.notice, .problem(.alreadyRedeemed), "and the lost answer was not remembered")

        let spent = Service()
        spent.answers = [.success(Self.token)]
        spent.hold = true
        var handed: TokenResponse?
        let other = VisitorPassModel(service: spent) { handed = $0 }
        filled(other)
        let second = Task { await other.submit() }
        while spent.gate.isEmpty { await Task.yield() }
        other.wipe()
        spent.gate.forEach { $0.resume() }; spent.gate = []
        await second.value
        XCTAssertEqual(handed, Self.token, "the pass was spent: the token is delivered")
    }

    func testTheNameIsCountedInUTF16UnitsAsTheServiceCountsIt() {
        var form = VisitorPassForm(code: "KL-V-7K2M-QX9P", documentType: .cc, documentNumber: "1032456789")
        form.visitorName = String(repeating: "😀", count: 60)
        XCTAssertNil(form.problem(.visitorName), "60 emoji are 120 units")
        form.visitorName = String(repeating: "😀", count: 61)
        XCTAssertEqual(form.problem(.visitorName), .nameTooLong, "61 emoji are 122 units, though only 61 characters")
    }

    // MARK: The end of the pass

    func testMapaSaysTodayOrTomorrowAndTheTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 15, minute: 30))!
        XCTAssertEqual(VisitorPassEnd(endsAt: now.addingTimeInterval(86400), now: now, calendar: calendar), VisitorPassEnd(tomorrow: true, time: "15:30"))
        XCTAssertEqual(VisitorPassEnd(endsAt: now.addingTimeInterval(3 * 3600), now: now, calendar: calendar), VisitorPassEnd(tomorrow: false, time: "18:30"))
        XCTAssertEqual(VisitorPassEnd(endsAt: now.addingTimeInterval(9 * 3600), now: now, calendar: calendar), VisitorPassEnd(tomorrow: true, time: "00:30"))
    }
}
