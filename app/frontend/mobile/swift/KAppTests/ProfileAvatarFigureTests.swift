import SwiftUI
import UIKit
import XCTest
@testable import KApp

@MainActor
final class ProfileAvatarFigureTests: XCTestCase {
    /// Every programme the university names on its site, and the seed's own "Tecnología en Desarrollo".
    func testEveryProgrammeOfTheKonradHasItsFigure() {
        let expected: [String: AvatarFigure] = [
            "Matemáticas": .maths,
            "Psicología": .psychology,
            "Administración de Negocios Internacionales": .trade,
            "Marketing": .marketing,
            "Ingeniería de Sistemas": .systems,
            "Ingeniería Industrial": .industrial,
            "Desarrollo de Software (Virtual)": .software,
            "Tecnología en Desarrollo": .software,
            "Administración en Seguridad y Salud en el Trabajo": .safety,
            "Administración de Empresas (Virtual)": .management,
            "Especialización en Gerencia Estratégica del Talento Humano": .management,
            "Maestría en Ciencia de Datos e Inteligencia Artificial": .data,
            "Especialización en Neuropsicología Clínica": .psychology,
        ]
        for (program, figure) in expected {
            XCTAssertEqual(AvatarFigure.career(program), figure, program)
        }
    }

    func testTheMortarboardIsOnlyForWhoFinished() {
        XCTAssertEqual(AvatarFigure(.student, program: "Marketing"), .marketing)
        XCTAssertEqual(AvatarFigure(.student, program: "Marketing", finished: true), .graduate)
        XCTAssertEqual(AvatarFigure(.student, program: "Un programa nuevo"), .plain)
        XCTAssertEqual(AvatarFigure(.student), .plain)
        XCTAssertEqual(AvatarFigure(.professor, finished: true), .professor)
        XCTAssertEqual(AvatarFigure(.staff), .staff)
        XCTAssertNil(AvatarFigure(.guest))
    }

    /// A misnamed or missing image draws nothing and fails nowhere else.
    func testEveryPieceOfEveryFigureIsInTheApp() {
        for figure in AvatarFigure.allCases {
            for layer in figure.layers() + figure.layers(small: true) {
                XCTAssertNotNil(UIImage(named: layer), layer)
            }
        }
    }

    /// The 14 on one page, at Perfil's size and small, to be looked at. Written only with
    /// `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let programs = [
            "Ingeniería de Sistemas", "Matemáticas", "Ingeniería Industrial", "Seguridad y Salud", "Psicología",
            "Datos", "Software", "Marketing", "Negocios Internacionales", "Administración",
        ]
        var people: [(ProfileRole, String?, Bool, String)] = [(.student, nil, true, "Terminó"), (.student, nil, false, "Sin carrera")]
        people += programs.map { (ProfileRole.student, String?.some($0), false, $0) }
        people += [(.professor, nil, false, "Profesor"), (.staff, nil, false, "Administrativo")]
        let grid = LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
            ForEach(people.indices, id: \.self) { index in
                let (role, program, finished, name) = people[index]
                VStack(spacing: 4) {
                    ProfileAvatar(photo: nil, initials: "LG", size: 96, role: role, program: program, finished: finished)
                    ProfileAvatar(photo: nil, initials: "LG", size: 34, role: role, program: program, finished: finished)
                    Text(name).font(.caption2).lineLimit(1)
                }
            }
        }
        .padding()
        .frame(maxHeight: .infinity, alignment: .top)
        .background(KColor.background)
        for (name, dark) in [("avatares-claro", false), ("avatares-oscuro", true)] {
            let image = try await AvatarAdjustScreenshots().render(grid, dark: dark, size: .large)
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
