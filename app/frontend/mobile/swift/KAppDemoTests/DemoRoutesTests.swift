import XCTest
@testable import KAppDemo

final class DemoRoutesTests: XCTestCase {

    private func answer(_ method: String, _ path: String, building: String? = nil, prefer: String? = nil) -> DemoAnswer {
        DemoRoutes.answer(method: method, path: path, buildingCode: building, prefer: prefer)
    }

    func testAReadIsTheFileOfItsMethodAndPath() {
        XCTAssertEqual(answer("GET", "/api/semaphore/me"), .file("get/api/semaphore/me.json"))
        XCTAssertEqual(answer("POST", "auth/refresh"), .file("post/auth/refresh.json"))
    }

    func testTheProfileFollowsThePreferHeader() {
        XCTAssertEqual(answer("GET", "api/users/me"), .file("get/api/users/me.student.json"))
        XCTAssertEqual(answer("GET", "api/users/me", prefer: "example=professor"), .file("get/api/users/me.professor.json"))
        XCTAssertEqual(answer("PATCH", "api/users/me", prefer: "example=staffAdmin"), .file("get/api/users/me.staffAdmin.json"))
        XCTAssertEqual(answer("GET", "api/users/me", prefer: "example="), .file("get/api/users/me.student.json"))
    }

    func testARoomIsPerBuilding() {
        XCTAssertEqual(answer("GET", "api/map/spaces/405", building: "EC"), .file("get/api/map/spaces/EC-405.json"))
    }

    func testAnyPlacementAnswersWithTheExamplePlan() {
        XCTAssertEqual(
            answer("PUT", "api/semaphore/me/plans/abc/placements/MAT101"),
            .file("put/api/semaphore/me/plans/any/placements/any.json")
        )
    }

    func testDeletingAndSigningOutHaveNoBody() {
        XCTAssertEqual(answer("DELETE", "api/semaphore/me/plans/abc"), .noContent)
        XCTAssertEqual(answer("POST", "auth/logout"), .noContent)
    }

    func testLostAndFoundIsReadOnlyForNow() {
        XCTAssertEqual(answer("GET", "api/lost-and-found/categories"), .file("get/api/lost-and-found/categories.json"))
        XCTAssertEqual(answer("GET", "api/lost-and-found/me/claims"), .file("get/api/lost-and-found/me/claims.json"))
        XCTAssertEqual(answer("POST", "api/lost-and-found/items/x/claims"), .notFound)
        XCTAssertEqual(answer("POST", "api/lost-and-found/me/claims/x/delivery-code"), .notFound)
        XCTAssertEqual(answer("POST", "api/lost-and-found/me/claims/x/cancel"), .notFound)
    }

    func testDirectionsFollowTheStairsAndTheStartingBuilding() {
        XCTAssertEqual(
            DemoRoutes.directionsFile(toBuilding: "EC", to: "405", stepFree: false, fromBuilding: nil),
            "get/api/map/directions/EC-405.json"
        )
        XCTAssertEqual(
            DemoRoutes.directionsFile(toBuilding: "EC", to: "405", stepFree: true, fromBuilding: "MU"),
            "get/api/map/directions/EC-405.stepfree.json"
        )
        XCTAssertEqual(
            DemoRoutes.directionsFile(toBuilding: "EC", to: "405", stepFree: false, fromBuilding: "MU"),
            "get/api/map/directions/EC-405.walk.json"
        )
    }
}
