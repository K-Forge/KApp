import UIKit
import XCTest
@testable import KApp

@MainActor
final class ProfileAvatarBadgeTests: XCTestCase {
    /// Every programme the university names on its site, and the seed's own "Tecnología en Desarrollo".
    func testEveryProgrammeOfTheKonradHasItsThing() {
        let expected = [
            "Matemáticas": "function",
            "Psicología": "brain",
            "Administración de Negocios Internacionales": "globe.americas.fill",
            "Marketing": "megaphone.fill",
            "Ingeniería de Sistemas": "laptopcomputer",
            "Ingeniería Industrial": "gearshape.fill",
            "Desarrollo de Software (Virtual)": "chevron.left.forwardslash.chevron.right",
            "Tecnología en Desarrollo": "chevron.left.forwardslash.chevron.right",
            "Administración en Seguridad y Salud en el Trabajo": "cross.case.fill",
            "Administración de Empresas (Virtual)": "chart.bar.fill",
            "Especialización en Gerencia Estratégica del Talento Humano": "chart.bar.fill",
            "Maestría en Ciencia de Datos e Inteligencia Artificial": "cpu",
            "Especialización en Neuropsicología Clínica": "brain",
        ]
        for (program, symbol) in expected {
            XCTAssertEqual(ProfileAvatar.careerSymbol(program), symbol, program)
            XCTAssertNotNil(UIImage(systemName: symbol), "\(symbol) is on this system")
        }
    }

    func testTheMortarboardIsOnlyForWhoFinished() {
        XCTAssertEqual(ProfileAvatar.badge(.student, program: "Marketing"), .thing("megaphone.fill"))
        XCTAssertEqual(ProfileAvatar.badge(.student, program: "Marketing", finished: true), .cap)
        XCTAssertEqual(ProfileAvatar.badge(.student, program: "Un programa nuevo"), .plain)
        XCTAssertEqual(ProfileAvatar.badge(.student), .plain)
        XCTAssertEqual(ProfileAvatar.badge(.professor, finished: true), .thing("book.fill"))
        XCTAssertNil(ProfileAvatar.badge(.guest))
    }
}
