import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import KApp

@MainActor
final class ProfilePhotoModelTests: XCTestCase {
    private var folder: URL!
    private var picks: URL!

    override func setUp() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("photo-model-\(UUID().uuidString)", isDirectory: true)
        folder = root.appendingPathComponent("avatars", isDirectory: true)
        picks = root.appendingPathComponent("picks", isDirectory: true)
        try? FileManager.default.createDirectory(at: picks, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

    private func image(_ width: Int, _ height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    private func pickedFile(_ width: Int = 800, _ height: Int = 600) throws -> URL {
        let url = picks.appendingPathComponent("\(UUID().uuidString).jpg")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image(width, height), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    private func crop(_ picture: ProfilePhotoModel.Picture) -> AvatarCrop {
        AvatarCrop(imageWidth: picture.image.width, imageHeight: picture.image.height, frame: 300)
    }

    func testPickingOpensAjustarAndSavingKeepsThePhotoForTheAccount() async throws {
        let store = LocalAvatar(folder: folder)
        let model = ProfilePhotoModel(store: store)
        model.useAccount("user-a")
        await model.loaded()
        XCTAssertNil(model.image)
        let file = try pickedFile()
        await model.pick(file)
        let picture = try XCTUnwrap(model.adjusting)
        XCTAssertEqual(picture.account, "user-a")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "the picker's copy is deleted")
        await model.save(crop(picture))
        XCTAssertNil(model.adjusting)
        XCTAssertEqual(model.image?.width, 512)
        XCTAssertNotNil(store.photo(userId: "user-a"))
        // Again, from the whole picture.
        await model.adjustAgain()
        XCTAssertEqual(model.adjusting?.image.width, 800)
    }

    func testAPictureThatCannotBeUsedSaysWhy() async throws {
        let model = ProfilePhotoModel(store: LocalAvatar(folder: folder))
        model.useAccount("user-a")
        let broken = picks.appendingPathComponent("broken.jpg")
        try Data("nada".utf8).write(to: broken)
        await model.pick(broken)
        XCTAssertEqual(model.problem, .picture(.damaged))
        XCTAssertNil(model.adjusting)
        XCTAssertFalse(model.busy)
    }

    func testAnotherAccountNeverSeesThePhotoOfTheFirstNotEvenForAMoment() async throws {
        let store = LocalAvatar(folder: folder)
        XCTAssertTrue(store.save(userId: "user-a", photo: image(512, 512), original: image(800, 600)))
        let model = ProfilePhotoModel(store: store)
        model.useAccount("user-a")
        await model.loaded()
        XCTAssertNotNil(model.image)
        model.useAccount("user-b")
        // At once, before anything is read: nothing of the first account.
        XCTAssertNil(model.image)
        await model.loaded()
        XCTAssertNil(model.image, "user-b has no photo")
        model.useAccount(nil)
        XCTAssertNil(model.image)
    }

    func testAnOldPickNeverOverwritesANewerChoice() async throws {
        let first = try pickedFile(800, 600), second = try pickedFile(300, 300)
        let gate = DispatchSemaphore(value: 0)
        let model = ProfilePhotoModel(store: LocalAvatar(folder: folder)) { url in
            // The first picture is slow to read: it is held until the second one has been read and shown.
            if url.lastPathComponent == first.lastPathComponent { gate.wait() }
            return PictureReader.read(url)
        }
        model.useAccount("user-a")
        let slow = Task { await model.pick(first) }
        while !model.busy { await Task.yield() }
        await model.pick(second)
        XCTAssertEqual(model.adjusting?.image.width, 300)
        gate.signal()
        await slow.value
        XCTAssertEqual(model.adjusting?.image.width, 300, "the old read arrived late and was dropped")
    }

    func testAPictureChosenForOneAccountIsNeverSavedForAnotherWhenTheSessionChanges() async throws {
        let store = LocalAvatar(folder: folder)
        let model = ProfilePhotoModel(store: store)
        model.useAccount("user-a")
        await model.pick(try pickedFile())
        let picture = try XCTUnwrap(model.adjusting)
        model.useAccount("user-b")
        XCTAssertNil(model.adjusting, "what was being adjusted is dropped with the account")
        await model.save(crop(picture))
        XCTAssertNil(store.photo(userId: "user-b"))
        XCTAssertNil(store.photo(userId: "user-a"), "and nothing was saved at all")
        XCTAssertNil(model.image)
    }

    func testRemovingDeletesTheFilesAndAFailureIsToldNotHidden() async throws {
        let store = LocalAvatar(folder: folder)
        XCTAssertTrue(store.save(userId: "user-a", photo: image(512, 512), original: image(300, 300)))
        let model = ProfilePhotoModel(store: store)
        model.useAccount("user-a")
        await model.loaded()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        await model.remove()
        XCTAssertEqual(model.problem, .couldNotRemove)
        XCTAssertNotNil(model.image, "it is still on the phone, and still shown")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        await model.remove()
        XCTAssertNil(model.image)
        XCTAssertNil(store.photo(userId: "user-a"))
        XCTAssertNil(store.original(userId: "user-a"))
    }
}
