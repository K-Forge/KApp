import SwiftUI
import XCTest
@testable import KApp

/// "Tu foto", Perfil's avatar and Inicio's, with an invented picture. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class ProfilePhotoScreenshots: XCTestCase {
    private let helper = AvatarAdjustScreenshots()

    private func model(withPhoto: Bool, problem: Bool = false) async throws -> ProfilePhotoModel {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        let store = LocalAvatar(folder: folder)
        if withPhoto {
            let original = helper.invented(800, 800)
            store.save(userId: "u", photo: try XCTUnwrap(LocalAvatar.crop(original, square: (0, 0, 800))), original: original)
        }
        let model = ProfilePhotoModel(store: store)
        model.useAccount("u")
        await model.loaded()
        return model
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let without = try await model(withPhoto: false), with = try await model(withPhoto: true)
        let band = ZStack { Color(red: 0.32, green: 0.15, blue: 0.4); ProfileAvatar(photo: with.image, initials: "LG", size: 34, onBand: true) }
            .frame(width: 120, height: 80)
        let card = VStack(spacing: 16) {
            ProfileAvatar(photo: with.image, initials: "LG", size: 72)
            ProfileAvatar(photo: nil, initials: "LG", size: 72)
        }.padding(24).background(KColor.background)
        let shots: [(String, UIImage)] = [
            ("tu-foto-sin-foto-claro", try await helper.render(ProfilePhotoSheet(model: without, initials: "LG") {}, dark: false, size: .large)),
            ("tu-foto-con-foto-claro", try await helper.render(ProfilePhotoSheet(model: with, initials: "LG") {}, dark: false, size: .large)),
            ("tu-foto-con-foto-oscuro", try await helper.render(ProfilePhotoSheet(model: with, initials: "LG") {}, dark: true, size: .large)),
            ("tu-foto-letra-grande", try await helper.render(ProfilePhotoSheet(model: with, initials: "LG") {}, dark: false, size: .accessibility3)),
            ("avatares-perfil-claro", try await helper.render(card, dark: false, size: .large)),
            ("avatar-inicio", try await helper.render(band, dark: false, size: .large)),
        ]
        for (name, image) in shots { try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")) }
    }
}
