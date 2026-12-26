import XCTest
@testable import KAppDemo

/// The demo's plans change while the app runs and follow the contract's rules for the example student
/// (level 8, with three courses in progress).
final class DemoPlansTests: XCTestCase {

    private typealias JSON = [String: Any]
    private var plans = DemoPlans(files: DemoFixtures.files)

    private func call(_ method: String, _ route: String, _ body: JSON? = nil) throws -> (status: Int, json: Any?) {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
        let answer = try XCTUnwrap(plans.handle(method: method, route: route, body: data))
        return (answer.status, answer.body.isEmpty ? nil : try JSONSerialization.jsonObject(with: answer.body))
    }

    private func list() throws -> [JSON] { try XCTUnwrap(call("GET", "api/semaphore/me/plans").json as? [JSON]) }
    private func create(_ name: String) throws -> (status: Int, json: JSON?) {
        let answer = try call("POST", "api/semaphore/me/plans", ["name": name, "pensumCode": "1015"])
        return (answer.status, answer.json as? JSON)
    }
    private func place(_ plan: String, _ item: String, _ level: Int, elective: String? = nil) throws -> (status: Int, json: JSON?) {
        var body: JSON = ["plannedLevel": level]
        if let elective { body["electiveSinuCode"] = elective }
        let answer = try call("PUT", "api/semaphore/me/plans/\(plan)/placements/\(item)", body)
        return (answer.status, answer.json as? JSON)
    }
    private var firstPlan: String { get throws { try XCTUnwrap(list().first?["id"] as? String) } }

    func testItStartsWithTheExamplePlan() throws {
        let all = try list()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0]["primary"] as? Bool, true)
    }

    func testANewPlanAppearsAndIsNotThePrimaryOne() throws {
        let made = try create("Otro plan")
        XCTAssertEqual(made.status, 201)
        XCTAssertEqual(made.json?["primary"] as? Bool, false)
        XCTAssertEqual(try list().count, 2)
    }

    func testTheFirstPlanOfAPensumIsThePrimaryOne() throws {
        let id = try firstPlan
        XCTAssertEqual(try call("DELETE", "api/semaphore/me/plans/\(id)").status, 204)
        XCTAssertEqual(try list().count, 0)
        XCTAssertEqual(try create("Nuevo").json?["primary"] as? Bool, true)
    }

    func testDeletingThePrimaryOnePromotesTheNextOne() throws {
        let second = try XCTUnwrap(try create("Segundo").json?["id"] as? String)
        _ = try create("Tercero")
        _ = try call("DELETE", "api/semaphore/me/plans/\(try firstPlan)")
        let all = try list()
        XCTAssertEqual(all.first?["id"] as? String, second)
        XCTAssertEqual(all.first?["primary"] as? Bool, true)
        XCTAssertEqual(all.filter { $0["primary"] as? Bool == true }.count, 1)
    }

    func testAPensumHoldsTenPlansAtMost() throws {
        for number in 2...10 { XCTAssertEqual(try create("Plan \(number)").status, 201) }
        let eleventh = try create("Plan 11")
        XCTAssertEqual(eleventh.status, 409)
        XCTAssertEqual(eleventh.json?["status"] as? Int, 409)
        XCTAssertNotNil(eleventh.json?["message"])
        XCTAssertEqual(try list().count, 10)
    }

    func testANameIsRequired() throws {
        XCTAssertEqual(try create("  ").status, 400)
    }

    func testAPendingCourseMovesToALaterLevelAndBack() throws {
        let id = try firstPlan
        let moved = try place(id, "59088", 11)
        XCTAssertEqual(moved.status, 200)
        let placements = try XCTUnwrap(moved.json?["placements"] as? [JSON])
        XCTAssertEqual(placements.first { $0["pensumItemCode"] as? String == "59088" }?["plannedLevel"] as? Int, 11)
        let back = try call("DELETE", "api/semaphore/me/plans/\(id)/placements/59088")
        XCTAssertEqual(back.status, 200)
        let after = try XCTUnwrap((back.json as? JSON)?["placements"] as? [JSON])
        XCTAssertNil(after.first { $0["pensumItemCode"] as? String == "59088" })
    }

    func testAMoveIsRememberedByTheNextRead() throws {
        _ = try place(try firstPlan, "59088", 12)
        let placements = try XCTUnwrap(list().first?["placements"] as? [JSON])
        XCTAssertEqual(placements.first { $0["pensumItemCode"] as? String == "59088" }?["plannedLevel"] as? Int, 12)
    }

    func testTheRulesOfTheContractAnswer400() throws {
        let id = try firstPlan
        XCTAssertEqual(try place(id, "99999", 9).status, 400, "an item that is not in the pensum")
        XCTAssertEqual(try place(id, "17070", 0).status, 400, "a level below 1")
        XCTAssertEqual(try place(id, "17070", 13).status, 400, "a level above 12")
        XCTAssertEqual(try place(id, "17070", 9, elective: "59214").status, 400, "an elective in a slot that is not one")
        XCTAssertEqual(try place(id, "59088", 5).status, 400, "a pending course before the student's level")
        XCTAssertEqual(try place(id, "11015", 9).status, 200, "the service has no rule against a passed course")
        XCTAssertEqual(try place(id, "59035", 9).status, 200, "nor against one in progress")
        XCTAssertEqual(try place(id, "17070", 12).status, 400, "a failed course goes only to the next period")
        XCTAssertEqual(try place(id, "17070", 9).status, 200, "and there it is allowed")
    }

    func testTakingBackWhatWasNeverMovedIs404() throws {
        let id = try firstPlan
        XCTAssertEqual(try call("DELETE", "api/semaphore/me/plans/\(id)/placements/59088").status, 404)
    }

    func testACourseAtItsOwnLevelIsKeptSoDeshacerFindsIt() throws {
        let id = try firstPlan
        // A passed course placed at its own level is kept, not dropped.
        XCTAssertEqual(try place(id, "11015", 1).status, 200)
        let placements = try XCTUnwrap(list().first?["placements"] as? [JSON])
        XCTAssertNotNil(placements.first { $0["pensumItemCode"] as? String == "11015" })
        XCTAssertEqual(try call("DELETE", "api/semaphore/me/plans/\(id)/placements/11015").status, 200)
    }

    func testAPlanForAnUnknownPensumIs404() throws {
        let answer = try call("POST", "api/semaphore/me/plans", ["name": "X", "pensumCode": "0000"])
        XCTAssertEqual(answer.status, 404)
    }

    func testAnUnknownPlanIsNotFound() throws {
        XCTAssertEqual(try place("nope", "17070", 9).status, 404)
        XCTAssertEqual(try call("DELETE", "api/semaphore/me/plans/nope").status, 404)
    }

    func testAnotherRouteIsNotPlans() {
        XCTAssertNil(plans.handle(method: "GET", route: "api/semaphore/me", body: Data()))
    }

    func testTheBackendStartsAgainWhenTheSessionEnds() async throws {
        let backend = DemoBackend(files: DemoFixtures.files)
        func send(_ method: String, _ path: String, _ body: String = "") async -> DemoResponse {
            var request = URLRequest(url: URL(string: "https://demo.invalid/" + path)!)
            request.httpMethod = method
            request.httpBody = Data(body.utf8)
            return await backend.answer(DemoRequest(request))
        }
        _ = await send("POST", "api/semaphore/me/plans", #"{"name":"Otro","pensumCode":"1015"}"#)
        var read = await send("GET", "api/semaphore/me/plans")
        var all = try XCTUnwrap(JSONSerialization.jsonObject(with: read.body) as? [JSON])
        XCTAssertEqual(all.count, 2)
        _ = await send("POST", "auth/logout")
        read = await send("GET", "api/semaphore/me/plans")
        all = try XCTUnwrap(JSONSerialization.jsonObject(with: read.body) as? [JSON])
        XCTAssertEqual(all.count, 1)
    }

    /// What the app sends and reads: its own request types in, its own decoder out.
    func testTheAppsOwnTypesRoundTrip() throws {
        let made = plans.handle(method: "POST", route: "api/semaphore/me/plans",
                                body: try JSONEncoder().encode(AcademicPlanRequest(name: "Con electiva", pensumCode: "1015")))
        let plan = try JSONDecoder().decode(AcademicPlan.self, from: try XCTUnwrap(made).body)
        XCTAssertEqual(plan.name, "Con electiva")
        let body = try JSONEncoder().encode(PlacementRequest(plannedLevel: 9, electiveSinuCode: "59214"))
        let moved = try XCTUnwrap(plans.handle(method: "PUT", route: "api/semaphore/me/plans/\(plan.id)/placements/59085", body: body))
        XCTAssertEqual(moved.status, 200)
        let after = try JSONDecoder().decode(AcademicPlan.self, from: moved.body)
        XCTAssertEqual(after.placements, [Placement(pensumItemCode: "59085", plannedLevel: 9, electiveSinuCode: "59214", electiveOffered: true)])
        // An explicit null is "no course chosen": the slot stays at its level, with nothing in it.
        let clear = try JSONEncoder().encode(PlacementRequest(plannedLevel: 9, electiveSinuCode: nil))
        let cleared = try XCTUnwrap(plans.handle(method: "PUT", route: "api/semaphore/me/plans/\(plan.id)/placements/59085", body: clear))
        XCTAssertEqual(try JSONDecoder().decode(AcademicPlan.self, from: cleared.body).placements,
                       [Placement(pensumItemCode: "59085", plannedLevel: 9, electiveSinuCode: nil, electiveOffered: nil)])
    }
}
