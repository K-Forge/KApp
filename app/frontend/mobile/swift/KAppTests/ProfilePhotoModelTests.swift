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

    // MARK: Review of #466

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var number = 0
        private var on = false
        func next() -> Int { lock.withLock { number += 1; return number } }
        var flag: Bool { get { lock.withLock { on } } set { lock.withLock { on = newValue } } }
    }

    private func solid(red: Bool, _ side: Int) -> CGImage {
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: red ? 1 : 0, green: 0, blue: red ? 0 : 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()!
    }

    private func isRed(_ image: CGImage) -> Bool {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel[0] > pixel[2]
    }

    func testSavesAndRemovalsAtTheSameTimeNeverLeaveHalfAPair() {
        let store = LocalAvatar(folder: folder)
        let redPhoto = solid(red: true, 64), redOriginal = solid(red: true, 128)
        let bluePhoto = solid(red: false, 64), blueOriginal = solid(red: false, 128)
        DispatchQueue.concurrentPerform(iterations: 60) { index in
            switch index % 3 {
            case 0: store.save(userId: "u", photo: redPhoto, original: redOriginal)
            case 1: store.save(userId: "u", photo: bluePhoto, original: blueOriginal)
            default: store.remove(userId: "u")
            }
        }
        let photo = store.photo(userId: "u"), original = store.original(userId: "u")
        XCTAssertEqual(photo == nil, original == nil, "both are there or neither is")
        if let photo, let original { XCTAssertEqual(isRed(photo), isRed(original), "both come from the same picture") }
    }

    func testAReadThatWasSlowNeverUndoesWhatWasSavedMeanwhile() async throws {
        let store = LocalAvatar(folder: folder)
        let gate = DispatchSemaphore(value: 0), calls = Box()
        let model = ProfilePhotoModel(store: store, loadPhoto: { store, id in
            if calls.next() == 1 { gate.wait(); return nil }
            return store.photo(userId: id)
        })
        model.useAccount("user-a")
        await model.pick(try pickedFile())
        await model.save(crop(try XCTUnwrap(model.adjusting)))
        XCTAssertNotNil(model.image)
        gate.signal()
        await model.loaded()
        XCTAssertNotNil(model.image, "the old read, which found nothing, is dropped")
    }

    func testASaveThatEndsLateStillShowsWhatIsOnTheDiskEvenIfAnotherPictureWasChosen() async throws {
        let gate = DispatchSemaphore(value: 0), started = Box(), calls = Box()
        let store = LocalAvatar(folder: folder, writeFile: { data, url in
            if calls.next() == 1 { started.flag = true; gate.wait() }
            try LocalAvatar.writeProtected(data, to: url)
        })
        let model = ProfilePhotoModel(store: store)
        model.useAccount("user-a")
        await model.loaded()
        await model.pick(try pickedFile())
        let first = try XCTUnwrap(model.adjusting)
        let saving = Task { await model.save(crop(first)) }
        while !started.flag { try await Task.sleep(for: .milliseconds(10)) }
        await model.pick(try pickedFile(640, 640))
        let second = try XCTUnwrap(model.adjusting)
        gate.signal()
        await saving.value
        XCTAssertNotNil(model.image, "what was written for this account is what is shown")
        XCTAssertEqual(model.adjusting?.image.width, second.image.width, "the newer choice stays open")
    }

    func testAFailedSaveKeepsAjustarOpenToTryAgain() async throws {
        let failing = Box()
        failing.flag = true
        let store = LocalAvatar(folder: folder, writeFile: { data, url in
            if failing.flag { throw CocoaError(.fileWriteUnknown) }
            try LocalAvatar.writeProtected(data, to: url)
        })
        let model = ProfilePhotoModel(store: store)
        model.useAccount("user-a")
        await model.loaded()
        await model.pick(try pickedFile())
        let picture = try XCTUnwrap(model.adjusting)
        await model.save(crop(picture))
        XCTAssertEqual(model.problem, .couldNotSave)
        XCTAssertNotNil(model.adjusting, "the picture is still there")
        XCTAssertFalse(model.busy)
        failing.flag = false
        await model.save(crop(picture))
        XCTAssertNil(model.problem)
        XCTAssertNil(model.adjusting)
        XCTAssertNotNil(model.image)
    }

    // MARK: Review of #467

    func testAPictureThatArrivesLateNeverCountsAsNewerThanOneChosenAfterIt() async throws {
        let model = ProfilePhotoModel(store: LocalAvatar(folder: folder))
        model.useAccount("user-a")
        await model.loaded()
        let first = model.beginPick()
        XCTAssertTrue(model.picking)
        XCTAssertTrue(model.busy, "something shows while it is brought over")
        let second = model.beginPick()
        let slow = try pickedFile(), quick = try pickedFile(640, 640)
        await model.pick(quick, turn: second)
        XCTAssertEqual(model.adjusting?.image.width, 640)
        XCTAssertFalse(model.picking)
        await model.pick(slow, turn: first)
        XCTAssertEqual(model.adjusting?.image.width, 640, "the old one is thrown away")
        XCTAssertFalse(FileManager.default.fileExists(atPath: slow.path), "and so is its copy")
        model.pickFailed(turn: first)
        XCTAssertNil(model.problem, "an old turn failing says nothing either")
    }

    func testGivingUpOnAPictureOnItsWayFreesTheSheetAndDropsTheCopy() async throws {
        let model = ProfilePhotoModel(store: LocalAvatar(folder: folder))
        model.useAccount("user-a")
        await model.loaded()
        let turn = model.beginPick()
        model.cancelPick()
        XCTAssertFalse(model.busy)
        XCTAssertFalse(model.picking)
        let late = try pickedFile()
        await model.pick(late, turn: turn)
        XCTAssertNil(model.adjusting)
        XCTAssertFalse(FileManager.default.fileExists(atPath: late.path))
    }

    func testClosingTheSheetForgetsWhatWasBeingAdjustedAndTheNotice() async throws {
        let model = ProfilePhotoModel(store: LocalAvatar(folder: folder))
        model.useAccount("user-a")
        await model.loaded()
        await model.pick(try pickedFile())
        XCTAssertNotNil(model.adjusting)
        model.closed()
        XCTAssertNil(model.adjusting, "opening it again does not lead to the picture of before")
        await model.pick(try pickedFile(10, 10))
        XCTAssertNotNil(model.problem)
        model.closed()
        XCTAssertNil(model.problem)
        // A picture still on its way when it closes is dropped.
        let turn = model.beginPick()
        model.closed()
        await model.pick(try pickedFile(), turn: turn)
        XCTAssertNil(model.adjusting)
    }

    func testTheCopiesLeftByAClosedAppAreDeletedButNotTheOneInUse() throws {
        let kept = picks.appendingPathComponent("\(PickedPicture.prefix)in-use")
        let left = picks.appendingPathComponent("\(PickedPicture.prefix)left-over")
        let other = picks.appendingPathComponent("not-ours.jpg")
        for url in [kept, left, other] { try Data([1]).write(to: url) }
        PickedPicture.removeLeftovers(in: picks, keeping: [kept])
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: left.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
    }
}
