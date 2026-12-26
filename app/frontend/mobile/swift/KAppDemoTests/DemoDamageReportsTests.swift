import XCTest
@testable import KAppDemo

/// Damage reports held to the service's rules (the contract's `damage-reports.openapi.yaml`) and no stricter.
final class DemoDamageReportsTests: XCTestCase {

    private typealias JSON = [String: Any]
    private var now = DemoClock.start(in: TimeZone(identifier: "UTC")!)
    private var demo = DemoDamageReports(files: DemoFixtures.files)

    private let lightingMine = "6b1f3a52-8c4d-4e07-9a3b-5d2e7f8c1a40"
    private let elevator = "c93e5d17-2a68-4b4f-8e01-7f6a9d3b2c85"
    private let plumbing = "f2a6c814-3b97-4d05-8e1a-9c7d5b0e3a62"
    private let dismissedMine = "8a4e0b36-d1f7-4c52-b9a8-3e6c5d7f2b19"
    private let resolved = "3c7f1e92-6d40-4a8b-9e53-b1a0d8c4f627"
    private let text = "El proyector del aula tiene la imagen partida en dos colores."

    private func call(_ method: String, _ route: String, query: [String: String] = [:], _ body: JSON? = nil) throws -> (status: Int, json: JSON?, headers: [String: String]) {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
        let answer = try XCTUnwrap(demo.handle(method: method, route: "api/damage-reports/" + route, query: query, body: data, now: now))
        return (answer.status, (try? JSONSerialization.jsonObject(with: answer.body)) as? JSON, answer.headers)
    }

    private func items(_ route: String, _ query: [String: String] = [:]) throws -> [JSON] {
        try XCTUnwrap(call("GET", route, query: query).json?["items"] as? [JSON])
    }

    private func send(_ category: String = "EQUIPMENT", _ description: String? = nil, place: JSON = ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "301"]) throws -> (status: Int, json: JSON?, headers: [String: String]) {
        try call("POST", "reports", ["categoryCode": category, "description": description ?? text, "place": place])
    }

    private func ids(_ list: [JSON]) -> [String] { list.compactMap { $0["id"] as? String } }

    // MARK: Reading

    func testTheCategoriesAreTheContractsTen() throws {
        let list = try items("categories")
        XCTAssertEqual(list.count, 10)
        XCTAssertEqual(list.first?["code"] as? String, "LIGHTING")
    }

    func testTheOpenListIsNewestFirstAndHasNoClosedReport() throws {
        let list = try items("reports")
        XCTAssertEqual(ids(list).first, plumbing)
        XCTAssertFalse(ids(list).contains(dismissedMine), "a dismissed report is not public, not even the caller's")
        XCTAssertFalse(ids(list).contains(resolved), "a resolved one is only listed when asked for")
        XCTAssertEqual(ids(try items("reports", ["status": "RESOLVED"])), [resolved])
    }

    func testTheTextOfAReportedReportIsHiddenFromEverybodyButItsAuthor() throws {
        let list = try items("reports")
        let others = try XCTUnwrap(list.first { $0["id"] as? String == plumbing })
        XCTAssertEqual(others["status"] as? String, "REPORTED")
        XCTAssertTrue(others["description"] is NSNull)
        XCTAssertNotNil(list.first { $0["id"] as? String == lightingMine }?["description"] as? String)
        XCTAssertNotNil(list.first { $0["id"] as? String == elevator }?["description"] as? String, "validated: public")
    }

    func testThePlaceFilterReturnsWhatIsAtOrBelowThePlace() throws {
        XCTAssertEqual(Set(ids(try items("reports", ["buildingCode": "EC", "floorCode": "P2"]))), [plumbing, lightingMine, elevator])
        XCTAssertEqual(ids(try items("reports", ["buildingCode": "EC", "floorCode": "P2", "spaceCode": "P2-ASC-BANOS"])), [elevator])
        XCTAssertEqual(ids(try items("reports", ["buildingCode": "BI"])).count, 1)
        XCTAssertEqual(try items("reports", ["buildingCode": "TK"]).count, 0)
        XCTAssertEqual(ids(try items("reports", ["categoryCode": "ELEVATOR"])), [elevator])
    }

    func testAFilterThatSkipsALevelOrAnUnknownValueIs400() throws {
        XCTAssertEqual(try call("GET", "reports", query: ["floorCode": "P2"]).status, 400)
        XCTAssertEqual(try call("GET", "reports", query: ["buildingCode": "EC", "spaceCode": "X"]).status, 400)
        XCTAssertEqual(try call("GET", "reports", query: ["status": "DISMISSED"]).status, 400)
        XCTAssertEqual(try call("GET", "reports", query: ["limit": "51"]).status, 400)
        XCTAssertEqual(try call("GET", "reports", query: ["limit": "0"]).status, 400)
    }

    func testThePagesFollowTheCursorAndACursorOfAnotherFilterIs400() throws {
        let first = try call("GET", "reports", query: ["limit": "2"])
        XCTAssertEqual((first.json?["items"] as? [JSON])?.count, 2)
        let cursor = try XCTUnwrap(first.json?["nextCursor"] as? String)
        let second = try call("GET", "reports", query: ["limit": "2", "cursor": cursor])
        XCTAssertEqual((second.json?["items"] as? [JSON])?.count, 2)
        XCTAssertTrue(Set(ids(try XCTUnwrap(first.json?["items"] as? [JSON]))).isDisjoint(with: ids(try XCTUnwrap(second.json?["items"] as? [JSON]))))
        XCTAssertEqual(try call("GET", "reports", query: ["limit": "2", "cursor": cursor, "buildingCode": "EC"]).status, 400)
        XCTAssertEqual(try call("GET", "reports", query: ["cursor": "garbage"]).status, 400)
        let last = try call("GET", "reports", query: ["limit": "50"])
        XCTAssertTrue(last.json?["nextCursor"] is NSNull)
    }

    func testAReportsDayIsBeforeTheDemosDay() throws {
        let days = try items("reports").compactMap { $0["reportedOn"] as? String }
        XCTAssertEqual(days.first, "2026-09-21")
        XCTAssertTrue(days.allSatisfy { $0 <= "2026-09-21" }, "nothing is dated after the demo's clock")
    }

    func testADismissedOrWithdrawnReportIs404ForOthersAndMineKeepsItsReason() throws {
        XCTAssertEqual(try call("GET", "reports/\(dismissedMine)").status, 200, "it is the caller's own")
        let mine = try items("me/reports")
        XCTAssertEqual(ids(mine).count, 2)
        XCTAssertNotNil(mine.first { $0["id"] as? String == dismissedMine }?["dismissalReason"] as? String)
        XCTAssertEqual(try call("GET", "reports/nope").status, 404)
        XCTAssertEqual(try items("me/reports", ["status": "DISMISSED"]).count, 1)
        XCTAssertEqual(try call("GET", "me/reports", query: ["status": "NOPE"]).status, 400)
    }

    // MARK: Sending

    func testANewReportIsReportedOwnedAndTheFirstPersonAffected() throws {
        let made = try send()
        XCTAssertEqual(made.status, 201)
        XCTAssertEqual(made.json?["status"] as? String, "REPORTED")
        XCTAssertEqual(made.json?["affectedCount"] as? Int, 1)
        XCTAssertEqual(made.json?["mine"] as? Bool, true)
        XCTAssertEqual(made.json?["description"] as? String, text, "its author reads their own text")
        XCTAssertEqual((made.json?["place"] as? JSON)?["spaceName"] as? String, "Aula 301")
        XCTAssertEqual(ids(try items("reports")).first, made.json?["id"] as? String)
        XCTAssertEqual(ids(try items("me/reports")).first, made.json?["id"] as? String)
    }

    func testAFormWithAnInvalidFieldIs400() throws {
        XCTAssertEqual(try send("NOPE").status, 400)
        XCTAssertEqual(try send("EQUIPMENT", "corto").status, 400)
        XCTAssertEqual(try send("EQUIPMENT", String(repeating: "a", count: 501)).status, 400)
        XCTAssertEqual(try send("EQUIPMENT", "          \n         ").status, 400)
        XCTAssertEqual(try send("EQUIPMENT", "Hola\u{0007} esto tiene un carácter de control").status, 400)
        XCTAssertEqual(try send(place: ["buildingCode": "ZZ"]).status, 400)
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "spaceCode": "301"]).status, 400, "a space needs its floor")
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "P2-BANO-H"]).status, 400, "a space of another floor")
    }

    func testTheSameDamageTwiceInTheSamePlaceIs409ButAnotherPlaceOrCategoryIsNot() throws {
        XCTAssertEqual(try send().status, 201)
        XCTAssertEqual(try send().status, 409)
        XCTAssertEqual(try send("CLEANING").status, 201)
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3"]).status, 201)
        // The example's own open lighting report is on that floor.
        XCTAssertEqual(try send("LIGHTING", place: ["buildingCode": "EC", "floorCode": "P2"]).status, 409)
    }

    func testTenOpenReportsIs409() throws {
        let rooms = ["301", "302", "303", "304", "305", "306", "307", "308", "309"]
        for (index, room) in rooms.enumerated() {
            XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": room]).status, 201)
            // Never more than four a day, so the limit of the day is not what is being tried.
            if index % 4 == 3 { now = now.addingTimeInterval(86_400) }
        }
        // One example is the caller's and open: with nine new ones that is ten.
        XCTAssertEqual(try send("CLEANING", place: ["buildingCode": "EC", "floorCode": "P3"]).status, 409)
    }

    func testTheSixthReportInADayIs429WithTheSecondsUntilTheOldestLeavesAndARefusedFormSpendsNone() throws {
        for room in ["301", "302", "303", "304"] {
            XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": room]).status, 201)
            now = now.addingTimeInterval(60)
        }
        XCTAssertEqual(try send("NOPE").status, 400)
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "305"]).status, 201, "the fifth is accepted: the 400 spent nothing")
        let refused = try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "306"])
        XCTAssertEqual(refused.status, 429)
        XCTAssertEqual(Int(refused.headers["Retry-After"] ?? ""), 86_400 - 4 * 60)
        now = now.addingTimeInterval(86_400)
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "306"]).status, 201)
    }

    func testTheTextIsTidiedLikeTheServiceDoesBeforeItIsChecked() throws {
        // A tab, a line break and `\r\n` become one space each (the service's `tidy`), then the ends are stripped.
        let made = try send("EQUIPMENT", "\n  El proyector\tdel aula\r\nmuestra la imagen partida.\t\n")
        XCTAssertEqual(made.status, 201)
        XCTAssertEqual(made.json?["description"] as? String, "El proyector del aula muestra la imagen partida.")
        // Ten characters only after tidying: spaces from line breaks do not count at the ends.
        XCTAssertEqual(try send("CLEANING", "\r\n\t corto \r\n\t").status, 400)
        // Any other control character is still refused.
        XCTAssertEqual(try send("CLIMATE", "El aire hace un ruido\u{0007} muy fuerte en el aula").status, 400)
        XCTAssertEqual(try send("CLIMATE", "El aire hace un ruido\u{0000} muy fuerte en el aula").status, 400)
    }

    func testTheRefusalsComeInTheServicesOrderTenOpenThenTheDayThenTheSameDamage() throws {
        let rooms = ["301", "302", "303", "304", "305"]
        for room in rooms { XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": room]).status, 201) }
        // Five in a day: repeating one of them is the sixth in 24 hours, and that is refused first.
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "301"]).status, 429)
        // A day later the day's count is free and the same damage is what refuses.
        now = now.addingTimeInterval(86_401)
        XCTAssertEqual(try send(place: ["buildingCode": "EC", "floorCode": "P3", "spaceCode": "301"]).status, 409)
    }

    // MARK: Joining and leaving

    func testJoiningAndLeavingAreIdempotentAndCountOnce() throws {
        let join = try call("PUT", "reports/\(elevator)/affected")
        XCTAssertEqual(join.status, 200)
        XCTAssertEqual(join.json?["affectedCount"] as? Int, 12)
        XCTAssertEqual(join.json?["affectedByMe"] as? Bool, true)
        XCTAssertEqual(try call("PUT", "reports/\(elevator)/affected").json?["affectedCount"] as? Int, 12)
        XCTAssertEqual(try items("reports").first { $0["id"] as? String == elevator }?["affectedByMe"] as? Bool, true)
        let leave = try call("DELETE", "reports/\(elevator)/affected")
        XCTAssertEqual(leave.json?["affectedCount"] as? Int, 11)
        XCTAssertEqual(try call("DELETE", "reports/\(elevator)/affected").json?["affectedCount"] as? Int, 11)
    }

    func testTheAuthorCannotJoinOrLeaveAndAClosedReportIsFrozen() throws {
        XCTAssertEqual(try call("PUT", "reports/\(lightingMine)/affected").status, 409)
        XCTAssertEqual(try call("DELETE", "reports/\(lightingMine)/affected").status, 409)
        XCTAssertEqual(try call("PUT", "reports/\(resolved)/affected").status, 409)
        XCTAssertEqual(try call("DELETE", "reports/\(resolved)/affected").status, 409)
        XCTAssertEqual(try call("PUT", "reports/missing/affected").status, 404)
    }

    func testSixtyChangesAnHourIs429ButARepeatIsFree() throws {
        for _ in 0..<30 {
            XCTAssertEqual(try call("PUT", "reports/\(elevator)/affected").status, 200)
            XCTAssertEqual(try call("DELETE", "reports/\(elevator)/affected").status, 200)
        }
        let refused = try call("PUT", "reports/\(elevator)/affected")
        XCTAssertEqual(refused.status, 429)
        XCTAssertNotNil(Int(refused.headers["Retry-After"] ?? ""))
        XCTAssertEqual(try call("DELETE", "reports/\(elevator)/affected").status, 200, "a repeat that changes nothing is free")
        now = now.addingTimeInterval(3_601)
        XCTAssertEqual(try call("PUT", "reports/\(elevator)/affected").status, 200)
    }

    // MARK: Withdrawing

    func testWithdrawingMyOwnNewReportLeavesEveryListButMine() throws {
        let id = try XCTUnwrap(send().json?["id"] as? String)
        let withdrawn = try call("POST", "reports/\(id)/withdraw")
        XCTAssertEqual(withdrawn.status, 200)
        XCTAssertEqual(withdrawn.json?["status"] as? String, "WITHDRAWN")
        XCTAssertFalse(ids(try items("reports")).contains(id))
        XCTAssertEqual(try items("me/reports", ["status": "WITHDRAWN"]).count, 1)
        XCTAssertEqual(try call("POST", "reports/\(id)/withdraw").status, 409, "it is final")
        // And the same damage can be sent again.
        XCTAssertEqual(try send().status, 201)
    }

    func testAReportOthersJoinedOrThatIsNotMineCannotBeWithdrawn() throws {
        XCTAssertEqual(try call("POST", "reports/\(lightingMine)/withdraw").status, 409, "three people are on it")
        XCTAssertEqual(try call("POST", "reports/\(elevator)/withdraw").status, 404, "not the caller's")
        XCTAssertEqual(try call("POST", "reports/\(dismissedMine)/withdraw").status, 409)
    }

    func testMaintenanceIsRefusedAndAnUnknownRouteIsNotOwned() throws {
        XCTAssertEqual(try call("GET", "maintenance/reports").status, 403)
        XCTAssertNil(demo.handle(method: "GET", route: "api/damage-reports/other", query: [:], body: Data(), now: now))
        XCTAssertNil(demo.handle(method: "GET", route: "api/lost-and-found/items", query: [:], body: Data(), now: now))
    }
}
