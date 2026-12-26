import XCTest
@testable import KAppDemo

/// Claiming, withdrawing, the code to collect and handing in, held to the service's rules (the contract's
/// `lost-and-found.openapi.yaml`) and no stricter.
final class DemoLostFoundDeskTests: XCTestCase {

    private typealias JSON = [String: Any]
    private let now = DemoClock.start(in: TimeZone(identifier: "UTC")!)
    private var desk = DemoLostFoundDesk(files: DemoFixtures.files)

    private let keysItem = "4c7e2a90-5b13-4d68-8f0a-1e9d3b6c7a25"
    private let bottleItem = "9d1b6e03-72a4-4c58-b3f9-6a0e8c5d2f71"
    private let phoneItem = "2a8f5c14-90e7-4b36-a1d2-7c3e6b9f0d48"
    private let confirmedClaim = "b3e8a1d6-0f42-4c97-8a5e-2d7f9c1b6e30"
    private let rejectedClaim = "71c05e9a-d824-4b3f-96a1-e8b2f4d0c357"

    private var items: [JSON] {
        ["items", "items.next"].flatMap { name in
            DemoFixtures.files.read("get/api/lost-and-found/\(name).json").map(DemoLostFound.items(in:)) ?? []
        }
    }

    private func call(_ method: String, _ route: String, _ body: JSON? = nil, at clock: Date? = nil) throws -> (status: Int, json: JSON?, headers: [String: String]) {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
        let answer = try XCTUnwrap(desk.handle(method: method, route: route, body: data, now: clock ?? now, days: 0, publicItems: desk.addedItems + items))
        return (answer.status, (try? JSONSerialization.jsonObject(with: answer.body)) as? JSON, answer.headers)
    }

    private func claim(_ item: String, _ text: String = "Es mío, tiene un llavero azul con tres llaves y un muñeco.") throws -> (status: Int, json: JSON?, headers: [String: String]) {
        try call("POST", "api/lost-and-found/items/\(item)/claims", ["description": text])
    }

    private func claimList() throws -> [JSON] {
        try XCTUnwrap(call("GET", "api/lost-and-found/me/claims").json?["items"] as? [JSON])
    }

    private func handIn(code: String = DemoLostFoundDesk.handInCode, at: Date? = nil, place: JSON = ["buildingCode": "EC", "floorCode": "P2"], category: String = "KEYS") throws -> (status: Int, json: JSON?, headers: [String: String]) {
        // The form is dated with the same clock the desk is given, here the device's.
        let device = Date()
        return try call("POST", "api/lost-and-found/items", [
            "handInCode": code, "categoryCode": category, "description": "Llavero azul con tres llaves.",
            "place": place, "foundAt": ISO8601DateFormatter().string(from: at ?? device),
        ], at: device)
    }

    // MARK: Claims

    func testItStartsWithTheExamplesClaims() throws {
        XCTAssertEqual(try claimList().compactMap { $0["status"] as? String }, ["CONFIRMED", "REJECTED"])
    }

    func testANewClaimIsPendingAndShowsInMyClaimsFirst() throws {
        let made = try claim(phoneItem)
        XCTAssertEqual(made.status, 201)
        XCTAssertEqual(made.json?["status"] as? String, "PENDING")
        let list = try claimList()
        XCTAssertEqual(list.count, 3)
        XCTAssertEqual(list.first?["id"] as? String, made.json?["id"] as? String)
        XCTAssertNil((list.first?["item"] as? JSON)?["description"], "a claim carries what the list shows, not more")
    }

    func testTheDescriptionHasTenToFiveHundredLetters() throws {
        XCTAssertEqual(try claim(phoneItem, "corto").status, 400)
        XCTAssertEqual(try claim(phoneItem, String(repeating: "a", count: 501)).status, 400)
    }

    func testAnObjectThatIsNotListedIs404() throws {
        XCTAssertEqual(try claim("00000000-0000-0000-0000-000000000000").status, 404)
    }

    func testAnObjectWithMyConfirmedClaimIsNotInStorageAnyMore409() throws {
        XCTAssertEqual(try claim(keysItem).status, 409)
    }

    func testTwoClaimsOnTheSameObjectAtMost() throws {
        // The example already holds one rejected claim on the bottle.
        XCTAssertEqual(try claim(bottleItem).status, 201)
        XCTAssertEqual(try claim(bottleItem).status, 409)
    }

    func testThreeOpenClaimsAtMost() throws {
        // Only three objects are listed and one is reserved, so two more are listed for this check.
        let more: [JSON] = (1...2).map { ["id": "extra-\($0)", "categoryCode": "KEYS", "categoryName": "Llaves", "place": [:] as JSON, "foundOn": "2026-12-01"] }
        func claimOn(_ id: String) throws -> Int {
            let body = try JSONSerialization.data(withJSONObject: ["description": "Es mío, tiene un llavero azul con llaves."])
            return try XCTUnwrap(desk.handle(method: "POST", route: "api/lost-and-found/items/\(id)/claims", body: body, now: now, days: 0, publicItems: items + more)).status
        }
        // The confirmed claim of the example is one open claim: two more are allowed, the third is not.
        XCTAssertEqual(try claimOn("extra-1"), 201)
        XCTAssertEqual(try claimOn("extra-2"), 201)
        XCTAssertEqual(try claimOn(phoneItem), 409)
    }

    func testICannotClaimWhatIHandedIn() throws {
        let handed = try XCTUnwrap(try handIn().json?["id"] as? String)
        XCTAssertEqual(try claim(handed).status, 409)
    }

    func testAPassedByClaimCanBeWithdrawnAndThenItIsFinal() throws {
        let id = try XCTUnwrap(try claim(phoneItem).json?["id"] as? String)
        let cancelled = try call("POST", "api/lost-and-found/me/claims/\(id)/cancel")
        XCTAssertEqual(cancelled.status, 200)
        XCTAssertEqual(cancelled.json?["status"] as? String, "CANCELLED")
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/\(id)/cancel").status, 409)
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/\(rejectedClaim)/cancel").status, 409)
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/nope/cancel").status, 404)
    }

    // MARK: The code to collect

    func testTheCodeIsOnlyForAConfirmedClaim() throws {
        let issued = try call("POST", "api/lost-and-found/me/claims/\(confirmedClaim)/delivery-code")
        XCTAssertEqual(issued.status, 201)
        let code = try XCTUnwrap(issued.json?["code"] as? String)
        XCTAssertNotNil(code.range(of: "^[A-HJ-KM-NP-Z2-9]{8}$", options: .regularExpression))
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/\(rejectedClaim)/delivery-code").status, 409)
        let pending = try XCTUnwrap(try claim(phoneItem).json?["id"] as? String)
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/\(pending)/delivery-code").status, 409)
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/nope/delivery-code").status, 404)
    }

    func testTheCodeLastsTenMinutesFromTheClockOfTheDateHeader() throws {
        let issued = try call("POST", "api/lost-and-found/me/claims/\(confirmedClaim)/delivery-code")
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "GMT")
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        let header = try XCTUnwrap(issued.headers["Date"].flatMap(format.date(from:)))
        XCTAssertEqual(header.timeIntervalSince1970, now.timeIntervalSince1970, accuracy: 1)
        let expires = try XCTUnwrap((issued.json?["expiresAt"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) })
        XCTAssertEqual(expires.timeIntervalSince(header), 600, accuracy: 1)
    }

    func testWithdrawingTheConfirmedClaimTakesTheCodeAway() throws {
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/\(confirmedClaim)/cancel").status, 200)
        XCTAssertEqual(try call("POST", "api/lost-and-found/me/claims/\(confirmedClaim)/delivery-code").status, 409)
    }

    // MARK: Hand-in

    func testAnObjectHandedInIsInStorageAndAppearsInBothLists() throws {
        let made = try handIn()
        XCTAssertEqual(made.status, 201)
        XCTAssertEqual(made.json?["status"] as? String, "IN_STORAGE")
        XCTAssertEqual((made.json?["place"] as? JSON)?["floorName"] as? String, "Piso 2")
        XCTAssertEqual((made.json?["place"] as? JSON)?["buildingName"] as? String, "Edificio Central")
        XCTAssertEqual(desk.addedItems.first?["id"] as? String, made.json?["id"] as? String)
        XCTAssertNil(desk.addedItems.first?["description"], "the public list never carries the description")
        let mine = try XCTUnwrap(call("GET", "api/lost-and-found/me/handed-in").json?["items"] as? [JSON])
        XCTAssertEqual(mine.first?["id"] as? String, made.json?["id"] as? String)
        XCTAssertEqual(mine.count, 2)
    }

    func testAWrongCodeIs403WithOneBody() throws {
        let wrong = try handIn(code: "ABCDEFGH")
        XCTAssertEqual(wrong.status, 403)
        XCTAssertEqual(desk.addedItems.count, 0)
    }

    func testAFormWithAnInvalidFieldIs400BeforeTheCodeIsLookedAt() throws {
        XCTAssertEqual(try handIn(code: "ABCDEFGH", category: "NOPE").status, 400)
        XCTAssertEqual(try handIn(place: ["buildingCode": "ZZ"]).status, 400)
        XCTAssertEqual(try handIn(place: ["buildingCode": "EC", "floorCode": "P2", "spaceCode": "NOPE"]).status, 400)
        XCTAssertEqual(try handIn(code: "short").status, 400)
    }

    func testWhenItWasFoundMayNotBeOlderThanThirtyDaysNorInTheFuture() throws {
        let device = Date()
        XCTAssertEqual(try handIn(at: device.addingTimeInterval(-31 * 86_400)).status, 400)
        XCTAssertEqual(try handIn(at: device.addingTimeInterval(3_600)).status, 400)
    }

    /// The app sends `foundAt` from `AppClock`, which is the demo's clock; the phone is months later than the demo.
    func testAHandInDatedByTheDemoClockIsAcceptedThroughTheBackend() async throws {
        let saved = AppClock.offset
        defer { AppClock.offset = saved }
        DemoClock.install()
        XCTAssertGreaterThan(abs(AppClock.offset), 86_400, "the demo day is not the device's day")
        let foundAt = AppClock.now().addingTimeInterval(-3_600)
        let backend = DemoBackend(files: DemoFixtures.files)
        let body = try JSONSerialization.data(withJSONObject: [
            "handInCode": DemoLostFoundDesk.handInCode, "categoryCode": "KEYS", "description": "Llavero azul con tres llaves.",
            "place": ["buildingCode": "EC", "floorCode": "P2"], "foundAt": ISO8601DateFormatter().string(from: foundAt),
        ])
        let answer = await backend.answer(DemoFixtures.request("POST", "api/lost-and-found/items", body: body))
        XCTAssertEqual(answer.status, 201)
        let made = try XCTUnwrap(JSONSerialization.jsonObject(with: answer.body) as? JSON)
        var campus = Calendar(identifier: .gregorian)
        campus.timeZone = TimeZone(identifier: "America/Bogota")!
        let day = campus.dateComponents([.year, .month, .day], from: foundAt)
        XCTAssertEqual(made["foundOn"] as? String, String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!))
    }
}
