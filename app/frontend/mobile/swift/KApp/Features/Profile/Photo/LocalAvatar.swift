import CoreGraphics
import Foundation
import ImageIO
import Observation
import UniformTypeIdentifiers

/// The profile photo kept on this phone (#459). `user.openapi.yaml` takes a photo only as a URL and has nowhere to upload one, so a
/// photo picked here stays here until there is.
///
/// One pair of files per account, so whoever signs in next on the same phone never sees the last person's face: the photo as
/// cropped, and the original it was cropped from, so Ajustar can start again from the whole picture.
///
/// What is written is **pixels only**: it is encoded again from the decoded image, so no location, camera or date goes with it.
/// The files are left out of the iCloud backup and protected on disk. Nothing here logs.
@Observable
@MainActor
final class LocalAvatar {
    /// Moves on every save and removal, so Inicio, alive behind Perfil, shows the new photo when it is next on screen.
    private(set) var changes = 0

    static let photoSide = 512
    private static let quality = 0.9

    private let folder: URL

    init(folder: URL) { self.folder = folder }

    /// The app's own folder, which nothing else reads.
    static func standard() -> LocalAvatar {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LocalAvatar(folder: base.appendingPathComponent("avatars", isDirectory: true))
    }

    func photo(userId: String) -> CGImage? { read(file(userId, "photo")) }

    func original(userId: String) -> CGImage? { read(file(userId, "original")) }

    /// Keeps `photo` and `original` for the account. `false` when the phone could not write them (nothing is left half done).
    @discardableResult
    func save(userId: String, photo: CGImage, original: CGImage) -> Bool {
        do {
            var directory = folder
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            guard let photoData = Self.jpeg(photo), let originalData = Self.jpeg(original) else { return false }
            try write(originalData, to: file(userId, "original"))
            try write(photoData, to: file(userId, "photo"))
            changes += 1
            return true
        } catch {
            return false
        }
    }

    func remove(userId: String) {
        try? FileManager.default.removeItem(at: file(userId, "photo"))
        try? FileManager.default.removeItem(at: file(userId, "original"))
        changes += 1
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

    private func write(_ data: Data, to url: URL) throws {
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
