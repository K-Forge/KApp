import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import KApp

@MainActor
final class ProfilePhotoTests: XCTestCase {
    private var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("avatars-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// A picture of invented pixels: a gradient, so a wrong crop shows.
    private func image(_ width: Int, _ height: Int) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for x in stride(from: 0, to: width, by: max(1, width / 8)) {
            context.setFillColor(CGColor(red: CGFloat(x) / CGFloat(width), green: 0.3, blue: 0.6, alpha: 1))
            context.fill(CGRect(x: x, y: 0, width: max(1, width / 8), height: height))
        }
        return context.makeImage()!
    }

    /// Writes `image` as a JPEG with an orientation and a made-up place in its properties.
    private func file(_ image: CGImage, orientation: Int = 1, place: Bool = false, name: String = "picked.jpg") throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        var properties: [CFString: Any] = [kCGImagePropertyOrientation: orientation]
        if place { properties[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 4.6, kCGImagePropertyGPSLongitude: -74.0] }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    // MARK: The crop

    func testAtZoomOneThePictureJustCoversTheFrameAndTheWholeShorterSideIsKept() {
        let crop = AvatarCrop(imageWidth: 1000, imageHeight: 500, frame: 300)
        XCTAssertEqual(crop.scale, 0.6, accuracy: 0.0001)
        let square = crop.sourceSquare()
        XCTAssertEqual(square.side, 500)
        XCTAssertEqual(square.left, 250)
        XCTAssertEqual(square.top, 0)
    }

    func testZoomAndMovesStayInsideThePicture() {
        var crop = AvatarCrop(imageWidth: 1000, imageHeight: 500, frame: 300)
        XCTAssertEqual(crop.moved(zoomBy: 10).zoom, AvatarCrop.maxZoom)
        XCTAssertEqual(crop.moved(zoomBy: 0.1).zoom, 1)
        crop = crop.moved(dx: 10_000, dy: 10_000)
        // At zoom 1 the frame is as tall as the picture: nothing to move vertically; horizontally up to the edge.
        XCTAssertEqual(crop.offsetY, 0)
        XCTAssertEqual(crop.offsetX, (1000 * 0.6 - 300) / 2, accuracy: 0.001)
        let square = crop.sourceSquare()
        XCTAssertEqual(square.left, 0)
        let zoomed = AvatarCrop(imageWidth: 1000, imageHeight: 500, frame: 300).zoomed(to: 2).moved(dx: -10_000, dy: -10_000)
        let far = zoomed.sourceSquare()
        XCTAssertEqual(far.side, 250)
        XCTAssertEqual(far.left + far.side, 1000)
        XCTAssertEqual(far.top + far.side, 500)
    }

    func testTheSquareIsRoundedNotTruncated() {
        let crop = AvatarCrop(imageWidth: 1000, imageHeight: 1000, frame: 300)
        XCTAssertEqual(crop.sourceSquare().side, 1000)
        XCTAssertEqual(AvatarCrop(imageWidth: 333, imageHeight: 333, frame: 300).sourceSquare().side, 333)
    }

    func testTheCroppedPhotoIsASquareOfTheAskedSide() throws {
        let photo = try XCTUnwrap(LocalAvatar.crop(image(800, 600), square: (left: 100, top: 0, side: 600)))
        XCTAssertEqual(photo.width, 512)
        XCTAssertEqual(photo.height, 512)
    }

    // MARK: Reading a picture

    func testAnUprightPictureIsReadAtItsOwnSizeAndAHugeOneIsReducedWhileItIsRead() throws {
        guard case .picture(let small) = PictureReader.read(try file(image(800, 600))) else { return XCTFail() }
        XCTAssertEqual([small.width, small.height], [800, 600])
        guard case .picture(let huge) = PictureReader.read(try file(image(4000, 3000), name: "huge.jpg")) else { return XCTFail() }
        XCTAssertEqual(max(huge.width, huge.height), PictureReader.maxSide)
        XCTAssertEqual(Double(huge.width) / Double(huge.height), 4.0 / 3.0, accuracy: 0.01)
    }

    func testTheOrientationIsAppliedSoAPortraitIsUpright() throws {
        // Stored 800 wide and 600 tall, marked "rotate 90°": it is a portrait.
        guard case .picture(let turned) = PictureReader.read(try file(image(800, 600), orientation: 6)) else { return XCTFail() }
        XCTAssertEqual([turned.width, turned.height], [600, 800])
    }

    func testAPictureTooSmallOrBrokenIsRefusedWithItsOwnReason() throws {
        guard case .problem(.tooSmall) = PictureReader.read(try file(image(800, 40), name: "thin.jpg")) else { return XCTFail("thin") }
        guard case .problem(.tooSmall) = PictureReader.read(try file(image(40, 40), name: "tiny.jpg")) else { return XCTFail("tiny") }
        let broken = folder.appendingPathComponent("broken.jpg")
        try Data("esto no es una imagen".utf8).write(to: broken)
        guard case .problem(.damaged) = PictureReader.read(broken) else { return XCTFail("broken") }
        // Cut short: ImageIO still builds a picture from what arrived (it reports the file complete), so the reader looks for the
        // end mark of a JPEG or a PNG and refuses the file rather than keep a photo with half a grey picture.
        let whole = try Data(contentsOf: try file(image(800, 600), name: "whole.jpg"))
        let cut = folder.appendingPathComponent("cut.jpg")
        try whole.prefix(whole.count / 3).write(to: cut)
        guard case .problem(.damaged) = PictureReader.read(cut) else { return XCTFail("cut jpeg") }
        let wholePNG = folder.appendingPathComponent("whole.png")
        let png = CGImageDestinationCreateWithURL(wholePNG as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(png, image(400, 300), nil)
        XCTAssertTrue(CGImageDestinationFinalize(png))
        if case .picture = PictureReader.read(wholePNG) {} else { XCTFail("a whole png is read") }
        let cutPNG = folder.appendingPathComponent("cut.png")
        let pngData = try Data(contentsOf: wholePNG)
        try pngData.prefix(pngData.count / 2).write(to: cutPNG)
        guard case .problem(.damaged) = PictureReader.read(cutPNG) else { return XCTFail("cut png") }
        guard case .problem(.unreadable) = PictureReader.read(folder.appendingPathComponent("nothing-here.jpg")) else { return XCTFail("missing") }
    }

    // MARK: What is kept

    func testWhatIsKeptIsPerAccountAndRemovingDeletesBoth() throws {
        let avatar = LocalAvatar(folder: folder)
        XCTAssertTrue(avatar.save(userId: "user-a", photo: image(512, 512), original: image(800, 600)))
        XCTAssertNotNil(avatar.photo(userId: "user-a"))
        XCTAssertEqual(avatar.original(userId: "user-a")?.width, 800)
        XCTAssertNil(avatar.photo(userId: "user-b"), "another account never sees it")
        XCTAssertNil(avatar.original(userId: "user-b"))
        XCTAssertTrue(avatar.save(userId: "user-b", photo: image(512, 512), original: image(300, 300)))
        XCTAssertTrue(avatar.remove(userId: "user-a"))
        XCTAssertNil(avatar.photo(userId: "user-a"))
        XCTAssertNil(avatar.original(userId: "user-a"))
        XCTAssertNotNil(avatar.photo(userId: "user-b"), "removing one account's photo leaves the other's")
        XCTAssertEqual(avatar.changes, 3)
    }

    func testAnIdThatLooksLikeAPathNeverLeavesTheFolder() throws {
        let avatar = LocalAvatar(folder: folder)
        XCTAssertTrue(avatar.save(userId: "../../etc/x", photo: image(512, 512), original: image(300, 300)))
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertTrue(names.allSatisfy { !$0.contains("/") && !$0.contains("..") && $0.hasSuffix(".jpg") }, "\(names)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.deletingLastPathComponent().appendingPathComponent("etc").path))
    }

    func testTheFilesAreOutOfTheBackupProtectedAndCarryNoMetadata() throws {
        let avatar = LocalAvatar(folder: folder)
        // The original comes from a picture with a place in it.
        guard case .picture(let picked) = PictureReader.read(try file(image(800, 600), place: true)) else { return XCTFail() }
        XCTAssertTrue(avatar.save(userId: "user-a", photo: try XCTUnwrap(LocalAvatar.crop(picked, square: (0, 0, 600))), original: picked))
        let saved = folder.appendingPathComponent("user-a-original.jpg")
        XCTAssertEqual(try saved.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        let protection = try FileManager.default.attributesOfItem(atPath: saved.path)[.protectionKey] as? FileProtectionType
        // The simulator may report none; a phone reports the level asked for.
        XCTAssertTrue(protection == nil || protection == .completeUntilFirstUserAuthentication || protection == FileProtectionType.none, "\(String(describing: protection))")
        for kind in ["photo", "original"] {
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(folder.appendingPathComponent("user-a-\(kind).jpg") as CFURL, nil))
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            XCTAssertNil(properties[kCGImagePropertyGPSDictionary], "\(kind) has no place")
            // The encoder may write the technical Exif (colour space, size); never when or with what it was taken.
            let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
            XCTAssertNil(exif[kCGImagePropertyExifDateTimeOriginal], "\(kind) has no date")
            XCTAssertNil(exif[kCGImagePropertyExifLensModel], "\(kind) has no lens")
            let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            XCTAssertNil(tiff[kCGImagePropertyTIFFMake], "\(kind) has no make")
            XCTAssertNil(tiff[kCGImagePropertyTIFFModel], "\(kind) has no model")
            XCTAssertTrue((properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1, "\(kind) is already upright")
        }
    }

    // MARK: Both change or neither

    private struct Full: Error {}

    func testWhenTheSecondWriteFailsTheOldPairIsStillThereAndSaveSaysFalse() throws {
        var writes = 0
        var failing = false
        let avatar = LocalAvatar(folder: folder) { data, url in
            writes += 1
            if failing && writes % 2 == 0 { throw Full() }
            try LocalAvatar.writeProtected(data, to: url)
        }
        let oldOriginal = image(800, 600), oldPhoto = image(512, 512)
        XCTAssertTrue(avatar.save(userId: "user-a", photo: oldPhoto, original: oldOriginal))
        let kept = try Data(contentsOf: folder.appendingPathComponent("user-a-original.jpg"))
        let keptPhoto = try Data(contentsOf: folder.appendingPathComponent("user-a-photo.jpg"))
        let changesBefore = avatar.changes
        failing = true
        writes = 0
        XCTAssertFalse(avatar.save(userId: "user-a", photo: image(512, 512), original: image(300, 300)))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("user-a-original.jpg")), kept, "the old original is untouched")
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("user-a-photo.jpg")), keptPhoto, "and so is the old photo")
        XCTAssertEqual(avatar.changes, changesBefore)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".tmp") }
        XCTAssertEqual(left, [], "no temporary file is left")
    }

    func testRemovingSaysWhetherBothAreGone() throws {
        let avatar = LocalAvatar(folder: folder)
        XCTAssertTrue(avatar.remove(userId: "nobody"), "what was never there counts as gone")
        XCTAssertTrue(avatar.save(userId: "user-a", photo: image(512, 512), original: image(300, 300)))
        // A file that cannot be deleted: the folder is made read-only.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        XCTAssertFalse(avatar.remove(userId: "user-a"))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        XCTAssertTrue(avatar.remove(userId: "user-a"))
    }

    // MARK: Transparency

    private func pixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return Array(bytes[0..<3])
    }

    func testATransparentPixelIsWhiteInThePhotoAndInTheOriginal() throws {
        // A PNG whose left half is clear.
        let context = CGContext(data: nil, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 100, y: 0, width: 100, height: 200))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("clear.png")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        guard case .picture(let picked) = PictureReader.read(url) else { return XCTFail() }
        XCTAssertEqual(pixel(picked, x: 20, y: 100), [255, 255, 255], "read: clear is white")
        let avatar = LocalAvatar(folder: folder)
        let photo = try XCTUnwrap(LocalAvatar.crop(picked, square: (0, 0, 200)))
        XCTAssertEqual(pixel(photo, x: 20, y: 256), [255, 255, 255], "the photo: white, not black")
        XCTAssertTrue(avatar.save(userId: "user-a", photo: photo, original: picked))
        let keptPhoto = try XCTUnwrap(avatar.photo(userId: "user-a")), keptOriginal = try XCTUnwrap(avatar.original(userId: "user-a"))
        for (name, image) in [("photo", keptPhoto), ("original", keptOriginal)] {
            let p = pixel(image, x: 20, y: image.height / 2)
            XCTAssertTrue(p.allSatisfy { $0 >= 250 }, "\(name) on disk is white: \(p)")
        }
    }

    // MARK: Where a picture ends

    private func jpegData(_ width: Int = 800, _ height: Int = 600) throws -> Data {
        try Data(contentsOf: try file(image(width, height), name: "base-\(UUID().uuidString).jpg"))
    }

    func testAJpegWithOtherDataAfterItsEndIsStillRead() throws {
        // A motion photo's video, or a maker's block, comes after the picture: 5 KB of it.
        let whole = try jpegData() + Data((0..<5_000).map { UInt8($0 % 251) })
        let url = folder.appendingPathComponent("trailing.jpg")
        try whole.write(to: url)
        guard case .picture = PictureReader.read(url) else { return XCTFail("a good photo with data after it was refused") }
    }

    func testACutJpegWhoseExifHasAThumbnailWithItsOwnEndIsStillCut() throws {
        // A JPEG whose APP1 carries a small JPEG (with its own FF D9), cut in the middle of the main picture's data.
        let thumbnail = try jpegData(80, 60)
        var app1 = Data("Exif\0\0".utf8) + thumbnail
        let length = app1.count + 2
        app1 = Data([0xFF, 0xE1, UInt8(length >> 8), UInt8(length & 0xFF)]) + app1
        let main = try jpegData()
        let withThumbnail = main.prefix(2) + app1 + main.dropFirst(2)
        let cut = Data(withThumbnail.prefix(withThumbnail.count * 2 / 3))
        XCTAssertTrue(PictureReader.jpegIsCut(cut))
        XCTAssertFalse(PictureReader.jpegIsCut(Data(withThumbnail)), "whole, with the thumbnail, is not cut")
        let url = folder.appendingPathComponent("cut-thumb.jpg")
        try cut.write(to: url)
        guard case .problem(.damaged) = PictureReader.read(url) else { return XCTFail("cut with a thumbnail") }
    }

    func testAPngWithDataAfterIendIsStillRead() throws {
        let png = folder.appendingPathComponent("trailing.png")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image(400, 300), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let whole = try Data(contentsOf: png)
        XCTAssertFalse(PictureReader.pngIsCut(whole))
        try (whole + Data(repeating: 7, count: 5_000)).write(to: png)
        guard case .picture = PictureReader.read(png) else { return XCTFail("png with data after IEND") }
        XCTAssertTrue(PictureReader.pngIsCut(whole.prefix(whole.count - 20)))
    }

    func testAnInventedLengthNeverRunsPastTheFileOrCrashes() throws {
        // A segment that says it is 65535 bytes long in a file of a few: the file stops inside it, which is a cut.
        let beyond = Data([0xFF, 0xD8, 0xFF, 0xE0, 0xFF, 0xFF, 0x00, 0x01, 0x02])
        XCTAssertTrue(PictureReader.jpegIsCut(beyond))
        // A length under 2 cannot be: the structure is not understood, so it is not called cut.
        XCTAssertFalse(PictureReader.jpegIsCut(Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x01, 0x00, 0x00, 0x00])))
        // A PNG chunk of 4 GB in a small file; and a negative-looking length.
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        XCTAssertTrue(PictureReader.pngIsCut(Data(signature + [0xFF, 0xFF, 0xFF, 0xFF, 0x49, 0x44, 0x41, 0x54, 0, 0, 0, 0])))
        // Not a JPEG, not a PNG, empty: nothing is called cut.
        XCTAssertFalse(PictureReader.jpegIsCut(Data()))
        XCTAssertFalse(PictureReader.jpegIsCut(Data("no es una imagen".utf8)))
        XCTAssertFalse(PictureReader.pngIsCut(Data()))
        XCTAssertFalse(PictureReader.pngIsCut(Data("no es una imagen".utf8)))
    }
}
