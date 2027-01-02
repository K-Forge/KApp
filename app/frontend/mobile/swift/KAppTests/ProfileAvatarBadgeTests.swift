import UIKit
import SwiftUI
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

    /// Over the purple band the figure is white; its badge's disc is white too in light mode, and the symbol on it
    /// once was as well.
    @MainActor
    func testTheBadgeSymbolIsSeenOnItsDisc() throws {
        for scheme in [ColorScheme.light, .dark] {
            let avatar = ProfileAvatar(photo: nil, initials: "LG", size: 100, onBand: true, role: .professor)
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: avatar)
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            var pixels = [UInt8](repeating: 0, count: 100 * 100 * 4)
            let context = try XCTUnwrap(CGContext(
                data: &pixels, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 100, height: 100))
            // The middle of the disc, where the symbol is: centred at (69, 69).
            var brightness: [Int] = []
            for y in 60...78 {
                for x in 60...78 {
                    let at = (y * 100 + x) * 4
                    brightness.append((Int(pixels[at]) + Int(pixels[at + 1]) + Int(pixels[at + 2])) / 3)
                }
            }
            let spread = try XCTUnwrap(brightness.max()) - (try XCTUnwrap(brightness.min()))
            XCTAssertGreaterThan(spread, 80, "the symbol stands out from its disc, \(scheme)")
        }
    }

}
