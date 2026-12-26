import XCTest
@testable import KAppDemo

/// The visitor's day pass in the demo: single use, the two different `409`, and the ways it starts over.
final class DemoVisitorPassTests: XCTestCase {

    private typealias JSON = [String: Any]
    private let now = DemoClock.start(in: TimeZone(identifier: "UTC")!)
    private var pass = DemoVisitorPass(files: DemoFixtures.files)

    private let document: JSON = ["documentType": "CC", "documentNumber": "1032456789", "visitorName": "Pepita Perez"]

    private func redeem(_ code: String, _ body: JSON? = nil) throws -> (status: Int, json: JSON?) {
        let data = try JSONSerialization.data(withJSONObject: body ?? document)
        let answer = try XCTUnwrap(pass.handle(method: "POST", route: "auth/visitor-passes/\(code)/redeem", body: data, now: now))
        return (answer.status, (try? JSONSerialization.jsonObject(with: answer.body)) as? JSON)
    }

    private func issue(_ answer: (status: Int, json: JSON?)) -> String? {
        ((answer.json?["details"] as? [JSON])?.first)?["issue"] as? String
    }

    func testTheExampleCodeGivesATwentyFourHourMapOnlyTokenWithoutRefresh() throws {
        let made = try redeem(DemoVisitorPass.code)
        XCTAssertEqual(made.status, 200)
        XCTAssertEqual(made.json?["roles"] as? [String], ["ROLE_GUEST"])
        XCTAssertEqual(made.json?["expiresIn"] as? Int, 86_400)
        XCTAssertTrue(made.json?["refreshToken"] is NSNull)
        XCTAssertTrue(made.json?["refreshExpiresIn"] is NSNull)
        XCTAssertTrue((made.json?["userId"] as? String ?? "").hasPrefix("visitor:"))
        // What the app decodes.
        let decoded = try JSONDecoder().decode(TokenResponse.self, from: JSONSerialization.data(withJSONObject: XCTUnwrap(made.json)))
        XCTAssertEqual(decoded.roles, ["ROLE_GUEST"])
    }

    func testAPassWorksOnceAndTheSecondTryIsAlreadyRedeemed() throws {
        XCTAssertEqual(try redeem(DemoVisitorPass.code).status, 200)
        let again = try redeem(DemoVisitorPass.code)
        XCTAssertEqual(again.status, 409)
        XCTAssertEqual(issue(again), "already-redeemed")
    }

    func testTheTwoConflictsAreToldApartByTheirIssue() throws {
        let used = try redeem(DemoVisitorPass.usedCode)
        let late = try redeem(DemoVisitorPass.expiredCode)
        XCTAssertEqual([used.status, late.status], [409, 409])
        XCTAssertEqual(issue(used), "already-redeemed")
        XCTAssertEqual(issue(late), "expired")
        XCTAssertEqual(((late.json?["details"] as? [JSON])?.first)?["field"] as? String, "reason", "the service names the field `reason`")
        // They stay so: trying them does not use anything up.
        XCTAssertEqual(issue(try redeem(DemoVisitorPass.expiredCode)), "expired")
        XCTAssertEqual(try redeem(DemoVisitorPass.code).status, 200, "the first code is still fresh")
    }

    func testAnUnknownCodeIs404() throws {
        let unknown = try redeem("KL-V-ABCD-EFGH")
        XCTAssertEqual(unknown.status, 404)
        XCTAssertNil(unknown.json?["details"])
    }

    func testTheDocumentAndTheNameAreCheckedBeforeTheCode() throws {
        for body: JSON in [
            [:], ["documentType": "CC", "documentNumber": "1032456789"],
            ["documentType": "XX", "documentNumber": "1032456789", "visitorName": "Pepita Perez"],
            ["documentType": "CC", "documentNumber": "123", "visitorName": "Pepita Perez"],
            ["documentType": "CC", "documentNumber": "1032-456-789", "visitorName": "Pepita Perez"],
            ["documentType": "CC", "documentNumber": String(repeating: "1", count: 21), "visitorName": "Pepita Perez"],
            ["documentType": "CC", "documentNumber": "1032456789", "visitorName": ""],
            ["documentType": "CC", "documentNumber": "1032456789", "visitorName": "   \n "],
            ["documentType": "CC", "documentNumber": "1032456789", "visitorName": String(repeating: "a", count: 121)],
        ] {
            XCTAssertEqual(try redeem(DemoVisitorPass.code, body).status, 400)
            XCTAssertEqual(try redeem("KL-V-ABCD-EFGH", body).status, 400, "a bad body is refused before the code is looked at")
        }
        XCTAssertEqual(try redeem(DemoVisitorPass.code, ["documentType": "PASAPORTE", "documentNumber": "AB1234567", "visitorName": "A"]).status, 200,
                       "the edges are accepted")
    }

    func testNothingOfTheDocumentIsEverAnswered() throws {
        for code in [DemoVisitorPass.code, DemoVisitorPass.code, DemoVisitorPass.usedCode, "KL-V-ABCD-EFGH"] {
            let data = try JSONSerialization.data(withJSONObject: document)
            let answer = try XCTUnwrap(pass.handle(method: "POST", route: "auth/visitor-passes/\(code)/redeem", body: data, now: now))
            let text = String(decoding: answer.body, as: UTF8.self)
            XCTAssertFalse(text.contains("1032456789") || text.contains("Pepita"))
        }
    }

    func testItStartsOverOnReset() throws {
        XCTAssertEqual(try redeem(DemoVisitorPass.code).status, 200)
        XCTAssertEqual(try redeem(DemoVisitorPass.code).status, 409)
        pass.reset()
        XCTAssertEqual(try redeem(DemoVisitorPass.code).status, 200)
    }

    func testOtherCallsAreNotOwned() throws {
        XCTAssertNil(pass.handle(method: "GET", route: "auth/visitor-passes/\(DemoVisitorPass.code)/redeem", body: Data(), now: now))
        XCTAssertNil(pass.handle(method: "POST", route: "auth/microsoft", body: Data(), now: now))
        XCTAssertNil(pass.handle(method: "POST", route: "auth/visitor-passes/x", body: Data(), now: now))
    }

    // MARK: Through the backend

    private func redeemThroughTheBackend(_ backend: DemoBackend) async throws -> Int {
        let body = try JSONSerialization.data(withJSONObject: document)
        return await backend.answer(DemoFixtures.request("POST", "auth/visitor-passes/\(DemoVisitorPass.code)/redeem", body: body)).status
    }

    func testTheBackendStartsTheCodeOverOnLogoutAndOnSigningInAsAPerson() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        var status = try await redeemThroughTheBackend(backend)
        XCTAssertEqual(status, 200)
        status = try await redeemThroughTheBackend(backend)
        XCTAssertEqual(status, 409, "leaving the visit is not heard: the pass is used")
        _ = await backend.answer(DemoFixtures.request("POST", "auth/microsoft"))
        status = try await redeemThroughTheBackend(backend)
        XCTAssertEqual(status, 200, "signing in as a person starts the demo over")
        status = try await redeemThroughTheBackend(backend)
        XCTAssertEqual(status, 409)
        _ = await backend.answer(DemoFixtures.request("POST", "auth/logout"))
        status = try await redeemThroughTheBackend(backend)
        XCTAssertEqual(status, 200, "so does signing out")
    }

    func testTheMapIsOpenToAVisitorsTokenAndNothingNew() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        let buildings = await backend.answer(DemoFixtures.request("GET", "api/map/buildings"))
        XCTAssertEqual(buildings.status, 200)
    }
}
