import CoreGraphics
import Foundation
import ImageIO

/// Why a picked picture cannot be used: what the person is told, so they can pick another.
enum PictureProblem: Equatable {
    /// The file is cut short or its data is broken.
    case damaged
    /// Too thin or too small to make a photo from.
    case tooSmall
    /// Anything else: the phone could not read it. Trying again may work.
    case unreadable
}

/// What reading a picture the person picked came to.
enum PictureResult {
    case picture(CGImage)
    case problem(PictureProblem)
}

/// Reads the pictures the person picks. The shorter side of a picture worth cropping a photo from is `minimumSide`.
enum PictureReader {
    static let minimumSide = 64
    /// The longer side a picture is reduced to while it is read: plenty for a 512-pixel photo, and small enough to keep while it is adjusted.
    static let maxSide = 1600

    /// The picture at `url`, at most `maxSide` pixels on its longer side, upright (the EXIF orientation applied).
    ///
    /// It is a **thumbnail made while reading**: the full picture is never decoded into memory, so a 100-megapixel panorama costs
    /// what a 1600-pixel one does. Nothing is logged: no error, and never the picture's address, which names a file on the phone.
    static func read(_ url: URL, maxSide: Int = PictureReader.maxSide) -> PictureResult {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return .problem(FileManager.default.isReadableFile(atPath: url.path) ? .damaged : .unreadable)
        }
        switch CGImageSourceGetStatus(source) {
        case .statusComplete: break
        case .statusIncomplete, .statusInvalidData, .statusUnknownType, .statusUnexpectedEOF: return .problem(.damaged)
        default: return .problem(.unreadable)
        }
        guard CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            return .problem(.damaged)
        }
        // The orientation turns the sides of a portrait: the check is on the picture as it will be seen.
        if min(width, height) < minimumSide { return .problem(.tooSmall) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return .problem(.damaged) }
        return min(image.width, image.height) < minimumSide ? .problem(.tooSmall) : .picture(image)
    }
}
