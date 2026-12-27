import XCTest
@testable import KApp

final class CourseNameTests: XCTestCase {
    private func check(_ raw: String, _ shown: String, line: UInt = #line) {
        XCTAssertEqual(CourseName.shown(raw), shown, line: line)
    }

    func testANameInCapitalsIsWrittenNormallyKeepingItsAccents() {
        check("DESARROLLO DE APLICACIONES MÓVILES", "Desarrollo de Aplicaciones Móviles")
        check("ÉTICA Y RESPONSABILIDAD SOCIAL", "Ética y Responsabilidad Social")
    }

    func testRomanNumeralsAndAcronymsStayAsTheyAre() {
        check("CÁLCULO II", "Cálculo II")
        check("REDES DE COMPUTADORES IV", "Redes de Computadores IV")
        check("GERENCIA DE PROYECTOS DE TI", "Gerencia de Proyectos de TI")
        check("BASES DE DATOS SQL", "Bases de Datos SQL")
        check("MODELADO 3D", "Modelado 3D")
        check("CIVIL", "Civil")
    }

    func testAConnectorOpensOrClosesWithItsCapital() {
        check("LA EMPRESA Y SU ENTORNO", "La Empresa y Su Entorno")
        check("SEMINARIO: EL OFICIO", "Seminario: El Oficio")
        check("INGLÉS NIVEL A", "Inglés Nivel A")
    }

    func testWordsJoinedOrInBrackets() {
        check("TALLER TEÓRICO-PRÁCTICO (INGLÉS)", "Taller Teórico-Práctico (Inglés)")
    }

    func testANameSomeoneWroteIsNotTouched() {
        check("Computación en la Nube", "Computación en la Nube")
        check("Gestión de TI", "Gestión de TI")
        check("", "")
    }
}
