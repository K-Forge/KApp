import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The profile photo kept on this phone (#459). `user.openapi.yaml` takes a photo only as a URL and has nowhere to upload one, so a
/// photo picked here stays here until there is.
///
/// One pair of files per account, so whoever signs in next on the same phone never sees the last person's face: the photo as
/// cropped, and the original it was cropped from, so Ajustar can start again from the whole picture.
///
/// What is written is **pixels only**: it is encoded again from the decoded image, so no location, camera or date goes with it.
/// The files are left out of the iCloud backup and protected on disk. Nothing here logs.
///
/// Not tied to the main thread: reading, encoding and writing a picture take time, and the screens call it from a background task.
final class LocalAvatar: @unchecked Sendable {
    /// Moves on every save and removal.
    var changes: Int { countLock.withLock { count } }
    private var count = 0
    private let countLock = NSLock()
    private func changed() { countLock.withLock { count += 1 } }

    /// Every operation on the files (a save, a removal, a read) goes through this one at a time: a read never sees half a pair, and two
    /// saves, or a removal during a save, never mix one picture's photo with another's original.
    private let filesLock = NSLock()

    static let photoSide = 512
    private static let quality = 0.9

    private let folder: URL
    private let writeFile: (Data, URL) throws -> Void

    /// `writeFile` is where a file's bytes reach the disk; a test replaces it to make a write fail.
    init(folder: URL, writeFile: @escaping (Data, URL) throws -> Void = LocalAvatar.writeProtected) {
        self.folder = folder
        self.writeFile = writeFile
    }

    /// The app's own folder, which nothing else reads.
    static func standard() -> LocalAvatar {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LocalAvatar(folder: base.appendingPathComponent("avatars", isDirectory: true))
    }

    func photo(userId: String) -> CGImage? { filesLock.withLock { read(file(userId, "photo")) } }

    func original(userId: String) -> CGImage? { filesLock.withLock { read(file(userId, "original")) } }

    /// Keeps `photo` and `original` for the account: **both change or neither does** (Ajustar must open the picture the photo came
    /// from). Both are written first to temporary files of the same folder; only when both are on the disk are they put in place,
    /// and if the second cannot be, the first goes back as it was. `false` when the phone could not (nothing of the old pair is lost).
    @discardableResult
    func save(userId: String, photo: CGImage, original: CGImage) -> Bool {
        filesLock.withLock { write(userId: userId, photo: photo, original: original) }
    }

    private func write(userId: String, photo: CGImage, original: CGImage) -> Bool {
        let manager = FileManager.default
        var directory = folder
        var staged: [URL] = []
        defer { staged.forEach { try? manager.removeItem(at: $0) } }
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            guard let photoData = Self.jpeg(photo), let originalData = Self.jpeg(original) else { return false }
            let originalTemp = folder.appendingPathComponent(".\(UUID().uuidString).tmp")
            let photoTemp = folder.appendingPathComponent(".\(UUID().uuidString).tmp")
            staged = [originalTemp, photoTemp]
            try writeFile(originalData, originalTemp)
            try writeFile(photoData, photoTemp)

            let originalFile = file(userId, "original"), photoFile = file(userId, "photo")
            let before = try? Data(contentsOf: originalFile)
            _ = try manager.replaceItemAt(originalFile, withItemAt: originalTemp)
            do {
                _ = try manager.replaceItemAt(photoFile, withItemAt: photoTemp)
            } catch {
                // The pair must not be half new: the old original goes back (or the new one goes if there was none).
                if let before { try? before.write(to: originalFile, options: .atomic) } else { try? manager.removeItem(at: originalFile) }
                return false
            }
            changed()
            return true
        } catch {
            return false
        }
    }

    /// Deletes both files of the account. `true` when neither is left (one that was never there counts), `false` when the phone
    /// could not delete one: it is a personal photo, so the person is told.
    @discardableResult
    func remove(userId: String) -> Bool {
        filesLock.withLock { delete(userId: userId) }
    }

    private func delete(userId: String) -> Bool {
        let manager = FileManager.default
        for kind in ["photo", "original"] {
            let url = file(userId, kind)
            if manager.fileExists(atPath: url.path) { try? manager.removeItem(at: url) }
        }
        changed()
        return !["photo", "original"].contains { manager.fileExists(atPath: file(userId, $0).path) }
    }

    /// The square `square` (left, top, side) of `original`, as a `side`-pixel photo.
    static func crop(_ original: CGImage, square: (left: Int, top: Int, side: Int), side: Int = photoSide) -> CGImage? {
        guard let part = original.cropping(to: CGRect(x: square.left, y: square.top, width: square.side, height: square.side)),
              let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .high
        context.draw(part, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }

    // MARK: Files

    /// The id is the API's, a UUID: only its letters, digits and dashes are kept (never a path).
    private func file(_ userId: String, _ kind: String) -> URL {
        let safe = userId.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        return folder.appendingPathComponent("\(safe)-\(kind).jpg")
    }

    private func read(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The default way to write: protected until first unlock, and out of the backup.
    nonisolated static func writeProtected(_ data: Data, to url: URL) throws {
        // Until the first unlock after a restart: readable by the app in the background, unreadable on a locked, just-started phone.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }

    /// A JPEG of the pixels alone: no properties are passed, so none are written.
    private static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
