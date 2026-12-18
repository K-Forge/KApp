import XCTest
@testable import KApp

/// The shapes of user 1.2.0 and auth 1.2.0, decoded from the contracts' own examples.
final class UserContractTests: XCTestCase {

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    func testAStudentProfileHasRolesAsAListAndAnAcademicBlock() throws {
        let profile = try decode(UserProfile.self, """
        {"id":"3f8a1c2e-7b4d-4e5a-9c6f-2d1b8e0a4c73","email":"pepito.perez@konradlorenz.edu.co",
         "firstName":"Pepito","lastName":"Perez Gomez",
         "avatarUrl":"https://cdn.kapp.konradlorenz.edu.co/avatars/3f8a1c2e.jpg",
         "roles":["ROLE_STUDENT"],"active":true,
         "academic":{"programCode":"506","programName":"Ingeniería de Sistemas","pensumCode":"1015","currentLevel":8}}
        """)
        XCTAssertEqual(profile.profileRole, .student)
        XCTAssertEqual(profile.academic?.programName, "Ingeniería de Sistemas")
        XCTAssertEqual(profile.academic?.currentLevel, 8)
    }

    func testAStaffAdministratorIsStaffAndHasNoAcademicBlock() throws {
        let profile = try decode(UserProfile.self, """
        {"id":"8e1c4f27-90ab-4d3e-b5f6-1a2b3c4d5e6f","email":"ana.ruiz@konradlorenz.edu.co",
         "firstName":"Ana","lastName":"Ruiz Mejía","avatarUrl":null,
         "roles":["ROLE_STAFF","ROLE_ADMIN"],"active":true,"academic":null}
        """)
        XCTAssertEqual(profile.profileRole, .staff)
        XCTAssertNil(profile.academic)
        XCTAssertNil(profile.avatarUrl)
    }

    func testAnUnassignedAccountDecodes() throws {
        let profile = try decode(UserProfile.self, """
        {"id":"1","email":"sinrol@konradlorenz.edu.co","firstName":"Sin","lastName":"Rol",
         "avatarUrl":null,"roles":["ROLE_UNASSIGNED"],"active":true,"academic":null}
        """)
        XCTAssertEqual(profile.profileRole, .unassigned)
    }

    func testAVisitorTokenHasNoRefreshToken() throws {
        let token = try decode(TokenResponse.self, """
        {"accessToken":"a","tokenType":"Bearer","expiresIn":86400,"refreshToken":null,
         "refreshExpiresIn":null,"userId":"visitor:7b1e","roles":["ROLE_GUEST"]}
        """)
        XCTAssertNil(token.refreshToken)
        XCTAssertTrue(Session(token, issuedAt: Date()).isVisitor)
    }

    func testTheSignInSaysItIsTheApp() throws {
        let body = try JSONEncoder().encode(MicrosoftSignInRequest(idToken: "id-token"))
        let json = try JSONSerialization.jsonObject(with: body) as? [String: String]
        XCTAssertEqual(json, ["idToken": "id-token", "client": "APP"])
    }
}
