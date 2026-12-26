import XCTest
@testable import KApp

/// Claiming an object and Mis reclamos (#380 PR 2, logic): limits before sending, one send at a time, a lost
/// answer confirmed by reading the claims, and a retire whose outcome is whatever the server says.
@MainActor
final class ClaimsTests: XCTestCase {

    private func claim(_ id: String, item: String = "obj", status: String = "PENDING") -> MyClaim {
        MyClaim(id: id, status: status, item: PublicItem(id: item, categoryCode: "KEYS", categoryName: "Llaves",
                place: LostPlace(buildingCode: "EC", buildingName: "Edificio Central", floorCode: nil, floorName: nil, spaceCode: nil, spaceName: nil), foundOn: "2026-12-22"),
                createdAt: "2026-12-23T13:02:44Z", updatedAt: "2026-12-23T13:02:44Z")
    }

    private final class Service: LostFoundService {
        var claimAnswer: Result<MyClaim, LostFoundProblem> = .failure(.offline)
        /// What the claims list answers on each read, in order; the last one repeats.
        var lists: [Result<[MyClaim], LostFoundProblem>] = [.success([])]
        var cancelAnswer: Result<MyClaim, LostFoundProblem> = .failure(.offline)
        var claimDelay: Duration?
        var listDelays: [Duration?] = []
        private(set) var claimCalls: [String] = []
        private(set) var cancelCalls: [String] = []
        private var reads = 0

        func categories() async throws -> [LostCategory] { [] }
        func items(filter: ItemFilter, cursor: String?, limit: Int) async throws -> PublicItemPage { PublicItemPage(items: [], nextCursor: nil) }
        func claim(itemId: String, description: String) async throws -> MyClaim {
            claimCalls.append(description)
            if let claimDelay { try await Task.sleep(for: claimDelay) }
            return try claimAnswer.get()
        }
        func myClaims(cursor: String?, limit: Int) async throws -> MyClaimPage {
            let index = reads
            reads += 1
            if index < listDelays.count, let wait = listDelays[index] { try await Task.sleep(for: wait) }
            let answer = lists[min(index, lists.count - 1)]
            return MyClaimPage(items: try answer.get(), nextCursor: nil)
        }
        func cancel(claimId: String) async throws -> MyClaim {
            cancelCalls.append(claimId)
            return try cancelAnswer.get()
        }
    }

    private let valid = "Es mío, un llavero azul con tres llaves y un muñeco verde."

    // MARK: the form's own limits

    func testBeforeSendingOfflineAndUnavailableSayNothingWasSent() {
        XCTAssertEqual(ClaimText.message(for: .editing(problem: .offline), length: 20)?.text, "Sin conexión. Tu reclamo no se envió; lo que escribiste sigue aquí.")
        XCTAssertEqual(ClaimText.message(for: .editing(problem: .unavailable), length: 20)?.text, "Objetos perdidos no está disponible por ahora. Tu reclamo no se envió.")
        XCTAssertEqual(ClaimText.message(for: .editing(problem: .failed), length: 20)?.text, "No pudimos enviar tu reclamo. Puedes intentarlo otra vez.")
    }

    func testTheLimitsAreCheckedAfterTrimmingAndNothingIsSentOutsideThem() async {
        let service = Service()
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send("   corto   ")
        XCTAssertEqual(model.state, .editing(tooShort: true))
        await model.send(String(repeating: "a", count: 501))
        XCTAssertEqual(model.state, .editing(tooLong: true))
        XCTAssertTrue(service.claimCalls.isEmpty)
        XCTAssertEqual(ClaimModel.length("  1234567890  "), 10)
    }

    func testTheTrimmedTextIsWhatIsSent() async {
        let service = Service()
        service.claimAnswer = .success(claim("c1"))
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send("  \(valid)  \n")
        XCTAssertEqual(service.claimCalls, [valid])
        XCTAssertEqual(model.state, .sent)
    }

    func testASecondTapWhileOneSendRunsIsIgnored() async throws {
        let service = Service()
        service.claimAnswer = .success(claim("c1"))
        service.claimDelay = .milliseconds(150)
        let model = ClaimModel(service: service, itemId: "obj")
        let first = Task { await model.send(valid) }
        try await Task.sleep(for: .milliseconds(30))
        await model.send(valid)
        await first.value
        XCTAssertEqual(service.claimCalls.count, 1)
    }

    // MARK: a lost answer is confirmed by reading, not assumed

    func testALostAnswerWithTheClaimInTheListIsSent() async {
        let service = Service()
        service.claimAnswer = .failure(.offline)
        service.lists = [.success([]), .success([claim("new")])]
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .sent)
    }

    func testAClaimThatArrivedAndWasRejectedMeanwhileIsStillSent() async {
        let service = Service()
        service.lists = [.success([]), .success([claim("new", status: "REJECTED")])]
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .sent, "the state does not matter: a new id on that object proves it arrived")
    }

    func testALookAlikeIsNotProofAndOnlyAReadListOffersToSendAgain() async {
        let service = Service()
        service.lists = [.success([claim("old")]), .success([claim("old")])]
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .notSent)
    }

    func testAClaimOnAnotherObjectIsNotProof() async {
        let service = Service()
        service.lists = [.success([]), .success([claim("new", item: "other")])]
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .notSent)
    }

    func testWhenTheListCannotBeReadNothingIsAffirmedNorOffered() async {
        let service = Service()
        service.lists = [.success([]), .failure(.offline)]
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .unsure)
    }

    func testIfTheClaimsCannotBeReadBeforeSendingNothingIsSent() async {
        let service = Service()
        service.lists = [.failure(.offline)]
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .editing(problem: .offline), "nothing was sent: the text stays and it can be tried again")
        XCTAssertTrue(service.claimCalls.isEmpty)
    }

    // MARK: refusals

    func testAConflictIsOneMessageUnlessTheListShowsAnOpenClaimOfMine() async {
        let service = Service()
        service.claimAnswer = .failure(.conflict)
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .editing(problem: .conflict))

        service.lists = [.success([]), .success([claim("mine", status: "PENDING")])]
        let again = ClaimModel(service: service, itemId: "obj")
        await again.send(valid)
        XCTAssertEqual(again.state, .alreadyClaimed)
    }

    func testABusyAnswerSaysItWasNotSentAndKeepsTheTextToEdit() async {
        let service = Service()
        service.claimAnswer = .failure(.busy(retryAfterSeconds: 7))
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(valid)
        XCTAssertEqual(model.state, .editing(problem: .busy(retryAfterSeconds: 7)))
        model.edit()
        XCTAssertEqual(model.state, .editing())
    }

    // MARK: Mis reclamos

    func testAFailedReadIsNeverNoClaims() async {
        let service = Service()
        service.lists = [.failure(.unavailable)]
        let model = MyClaimsModel(service: service)
        await model.load()
        XCTAssertEqual(model.listing, .failed(.unavailable))
    }

    func testARefreshThatFailsKeepsTheClaimsAndSaysTheyMayBeOld() async {
        let service = Service()
        service.lists = [.success([claim("a")]), .failure(.offline)]
        let model = MyClaimsModel(service: service)
        await model.load()
        await model.load()
        guard case .loaded(let claims, _, _, _, let stale) = model.listing else { return XCTFail("\(model.listing)") }
        XCTAssertEqual(claims.map(\.id), ["a"])
        XCTAssertEqual(stale, .offline)
    }

    func testAnEmptyListThatCannotBeRefreshedIsAFailure() async {
        let service = Service()
        service.lists = [.success([]), .failure(.offline)]
        let model = MyClaimsModel(service: service)
        await model.load()
        await model.load()
        XCTAssertEqual(model.listing, .failed(.offline))
    }

    func testRetiringReplacesTheClaimWithWhatTheServerAnswered() async {
        let service = Service()
        service.lists = [.success([claim("a"), claim("b")])]
        service.cancelAnswer = .success(claim("a", status: "CANCELLED"))
        let model = MyClaimsModel(service: service)
        await model.load()
        await model.retire("a")
        guard case .loaded(let claims, _, _, _, _) = model.listing else { return XCTFail("\(model.listing)") }
        XCTAssertEqual(claims.map(\.state), [.cancelled, .pending])
        XCTAssertNil(model.cancelNote)
        XCTAssertTrue(model.retiring.isEmpty)
    }

    func testARetireWhoseAnswerWasLostIsReadFromTheList() async {
        let service = Service()
        service.lists = [.success([claim("a")]), .success([claim("a", status: "CANCELLED")])]
        service.cancelAnswer = .failure(.offline)
        let model = MyClaimsModel(service: service)
        await model.load()
        await model.retire("a")
        XCTAssertNil(model.cancelNote, "it did arrive: nothing to say but the new state")
    }

    func testARefusedRetireReadsTheListAndSaysWhy() async {
        let service = Service()
        service.lists = [.success([claim("a", status: "CONFIRMED")]), .success([claim("a", status: "COMPLETED")])]
        service.cancelAnswer = .failure(.conflict)
        let model = MyClaimsModel(service: service)
        await model.load()
        await model.retire("a")
        XCTAssertEqual(model.cancelNote, .refused(.conflict))
        guard case .loaded(let claims, _, _, _, _) = model.listing else { return XCTFail("\(model.listing)") }
        XCTAssertEqual(claims.first?.state, .completed, "the list shows where it really stands")
    }

    func testALostRetireWithAnUnreadableListSaysNobodyKnows() async {
        let service = Service()
        service.lists = [.success([claim("a")]), .failure(.offline)]
        service.cancelAnswer = .failure(.offline)
        let model = MyClaimsModel(service: service)
        await model.load()
        await model.retire("a")
        XCTAssertEqual(model.cancelNote, .unknown)
    }

    func testASlowReadThatLeftBeforeTheCancelNeverBringsTheClaimBackToPending() async throws {
        let service = Service()
        service.lists = [.success([claim("a")]), .success([claim("a")])]
        service.listDelays = [nil, .milliseconds(200)]
        service.cancelAnswer = .success(claim("a", status: "CANCELLED"))
        let model = MyClaimsModel(service: service)
        await model.load()
        let refreshing = Task { await model.load() }
        try await Task.sleep(for: .milliseconds(40))
        await model.retire("a")
        await refreshing.value
        guard case .loaded(let claims, _, let loadingMore, _, _) = model.listing else { return XCTFail("\(model.listing)") }
        XCTAssertEqual(claims.first?.state, .cancelled)
        XCTAssertFalse(loadingMore)
    }

    func testEmojisCountAsTheServiceCountsThem() async {
        // 300 emojis are 300 characters but 600 UTF-16 units: the service answers 400 for them.
        let text = String(repeating: "😀", count: 300)
        XCTAssertEqual(ClaimModel.length(text), 600)
        let service = Service()
        let model = ClaimModel(service: service, itemId: "obj")
        await model.send(text)
        XCTAssertEqual(model.state, .editing(tooLong: true))
        XCTAssertTrue(service.claimCalls.isEmpty)
        service.claimAnswer = .success(claim("c1"))
        await model.send("😀😀😀😀😀")
        XCTAssertEqual(model.state, .sent, "ten units: long enough")
        XCTAssertEqual(service.claimCalls.count, 1)
    }

    func testAClaimStatusThisBuildDoesNotKnowStillDraws() {
        XCTAssertEqual(claim("a", status: "SOMETHING_NEW").state, .unknown)
        XCTAssertFalse(ClaimState.unknown.isOpen)
        XCTAssertTrue(ClaimState.pending.isOpen && ClaimState.confirmed.isOpen)
    }
}
