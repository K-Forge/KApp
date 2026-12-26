import XCTest
@testable import KApp

/// The words the two apps share (#468, rows 11, 14, 17 and 19): where they are built, not literal.
final class TextsLikeAndroidTests: XCTestCase {

    func testProfileSaysWhereTheDataComesFromAndWhereAMistakeIsFixed() {
        XCTAssertEqual(
            ProfileView.whereFrom(hasAcademic: false),
            "Tu nombre y tu correo vienen de tu cuenta de Microsoft. Si algo no está bien, se corrige allá."
        )
        XCTAssertEqual(
            ProfileView.whereFrom(hasAcademic: true),
            "Tu nombre y tu correo vienen de tu cuenta de Microsoft, y tus datos académicos de SINU. Si algo no está bien, se corrige allá."
        )
    }

    func testTheClassSheetSaysCodeAndGroupLikeAndroid() {
        XCTAssertEqual(ClassSheetText.codeAndGroup(code: "17070", group: "51"), "17070 · grupo 51")
    }

    func testTheSearchSaysHowManyOfTheMatchesAreShown() {
        XCTAssertEqual(CampusSearchResults.count(shown: 20, of: 143), "Mostrando 20 de 143")
        XCTAssertEqual(CampusSearchResults.count(shown: 1, of: 1), "Mostrando 1 de 1")
    }

    func testTheVisitorEntryIsAQuestionThenTheAction() {
        XCTAssertEqual(LoginText.visitorQuestion, "¿Vienes de visita?")
        XCTAssertEqual(LoginText.visitorAction, "Tengo un código de visitante")
    }
}
