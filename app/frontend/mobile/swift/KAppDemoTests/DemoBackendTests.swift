import XCTest
@testable import KAppDemo

final class DemoBackendTests: XCTestCase {

    private let backend = DemoBackend(files: DemoFixtures.files)

    func testAnExampleFileAnswers200WithItsBody() async {
        let answer = await backend.answer(DemoFixtures.request("GET", "api/semaphore/me"))
        XCTAssertEqual(answer.status, 200)
        XCTAssertEqual(answer.headers["Content-Type"], "application/json")
        XCTAssertFalse(answer.body.isEmpty)
    }

    func testAnUnknownRouteIs404WithTheServicesBody() async throws {
        let answer = await backend.answer(DemoFixtures.request("GET", "api/nothing/here"))
        XCTAssertEqual(answer.status, 404)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: answer.body) as? [String: Any])
        XCTAssertEqual(body["status"] as? Int, 404)
        XCTAssertEqual(body["path"] as? String, "/api/nothing/here")
    }

    /// The files `scripts/export-demo-map.py` writes, read by the app's own decoder.
    func testTheCampusFromAboveIsAnsweredAndCanBeDrawn() async throws {
        let ground = await backend.answer(DemoFixtures.request("GET", "api/map/campuses/Sede Principal/ground"))
        let buildings = await backend.answer(DemoFixtures.request("GET", "api/map/buildings"))
        XCTAssertEqual(ground.status, 200)
        let geometry = try XCTUnwrap(CampusMapGeometry(
            ground: JSONDecoder().decode(CampusGround.self, from: ground.body),
            buildings: JSONDecoder().decode([Building].self, from: buildings.body)
        ))
        XCTAssertNotNil(geometry.building("EC"))
    }

    func testSigningOutAnswers204() async {
        let answer = await backend.answer(DemoFixtures.request("POST", "auth/logout"))
        XCTAssertEqual(answer.status, 204)
        XCTAssertTrue(answer.body.isEmpty)
    }

    func testEveryProfileOfThePickerHasItsFile() async {
        for example in ["student", "professor", "staffAdmin"] {
            let answer = await backend.answer(
                DemoFixtures.request("GET", "api/users/me", headers: ["Prefer": "example=\(example)"])
            )
            XCTAssertEqual(answer.status, 200, example)
        }
    }

    /// Every call the app makes today has a file, so no screen opens on a 404 the demo could have answered.
    func testEveryCallTheAppMakesIsAnswered() async {
        let calls: [(String, String, [String: String])] = [
            ("POST", "auth/microsoft", [:]),
            ("POST", "auth/refresh", [:]),
            ("GET", "api/schedule/me", [:]),
            ("GET", "api/schedule/me/week", ["date": "2026-09-21"]),
            ("GET", "api/map/buildings", [:]),
            ("GET", "api/map/buildings/EC/floors/P4", [:]),
            ("GET", "api/map/spaces/405", ["buildingCode": "EC"]),
            ("GET", "api/semaphore/me", [:]),
            ("GET", "api/semaphore/me/summary", [:]),
            ("GET", "api/semaphore/me/eligible", [:]),
            ("GET", "api/semaphore/me/plans", [:]),
            // Creating a plan and moving a course are answered by `DemoPlans`, with the contract's rules (DemoPlansTests).
            ("GET", "api/catalog/pensums/1015", [:]),
            ("GET", "api/catalog/pensums/1015/electives", [:]),
            ("GET", "api/map/directions", ["toBuilding": "EC", "to": "405"]),
            ("GET", "api/map/directions", ["toBuilding": "EC", "to": "405", "stepFree": "true"]),
        ]
        for (method, path, query) in calls {
            let answer = await backend.answer(DemoFixtures.request(method, path, query: query))
            XCTAssertEqual(answer.status, 200, "\(method) \(path)")
        }
    }
}
