import XCTest
@testable import KApp

/// The profile role decides the tabs, as on Android (`destinationsFor`, issue #46 and #249).
final class ProfileRoleTests: XCTestCase {

    func testThePermissionsAreNotTheProfileRole() {
        XCTAssertEqual(ProfileRole.of(["ROLE_ADMIN", "ROLE_STAFF"]), .staff)
        XCTAssertNil(ProfileRole.of(["ROLE_ADMIN"]))
        XCTAssertNil(ProfileRole.of(["ROLE_SOMETHING_NEW"]))
    }

    func testAStudentSeesEveryTab() {
        XCTAssertEqual(KAppDestination.visible(to: .student), [.profile, .semaphore, .home, .map, .schedule])
    }

    func testAProfessorHasATimetableButNoSemaforo() {
        XCTAssertEqual(KAppDestination.visible(to: .professor), [.profile, .home, .map, .schedule])
    }

    func testStaffAndAnAccountWithNoRoleGetInicioMapaAndPerfil() {
        XCTAssertEqual(KAppDestination.visible(to: .staff), [.profile, .home, .map])
        XCTAssertEqual(KAppDestination.visible(to: .unassigned), [.profile, .home, .map])
    }

    func testARoleThisBuildDoesNotKnowGetsWhatEveryRoleShares() {
        XCTAssertEqual(KAppDestination.visible(to: nil), [.profile, .home, .map])
    }

    func testAVisitorGetsTheMapAlone() {
        XCTAssertEqual(KAppDestination.visible(to: .guest), [.map])
    }

    func testPerfilNamesEveryRoleInSpanish() {
        XCTAssertEqual(ProfileRole.unassigned.label, "Sin rol")
        XCTAssertEqual(ProfileRole.staff.label, "Administrativo")
    }

    func testTheGreetingTakesTheFirstGivenNameAndTwoInitials() {
        let greeting = Greeting(firstName: "Laura Marcela", lastName: "Gómez Restrepo")
        XCTAssertEqual(greeting.firstName, "Laura")
        XCTAssertEqual(greeting.initials, "LG")
        XCTAssertEqual(greeting.title, "Hola, Laura")
        XCTAssertEqual(Greeting.unknown.title, "Hola")
    }
}
