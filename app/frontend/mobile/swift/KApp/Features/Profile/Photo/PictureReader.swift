import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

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
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return .problem(.damaged) }
        // ImageIO calls a file cut short "complete" (its status is `.statusComplete` and it still gives a thumbnail with a grey
        // half), so its own status cannot tell. For the two formats that end with a known mark, the end is looked for.
        if isCutShort(url, type: CGImageSourceGetType(source) as String?) { return .problem(.damaged) }
        guard let image = flattenedOnWhite(thumbnail) else { return .problem(.unreadable) }
        return min(image.width, image.height) < minimumSide ? .problem(.tooSmall) : .picture(image)
    }

    /// Whether the file ends where its format says it ends: a JPEG with its end-of-image marker (`FF D9`) and a PNG with its
    /// `IEND` chunk, looking only at the last bytes. Any other format cannot be told, and is not called cut.
    static func isCutShort(_ url: URL, type: String?) -> Bool {
        guard let type, type == UTType.jpeg.identifier || type == UTType.png.identifier,
              let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return false }
        let tail = min(size, 64)
        guard (try? handle.seek(toOffset: size - tail)) != nil, let bytes = try? handle.read(upToCount: Int(tail)) else { return false }
        if type == UTType.png.identifier { return bytes.range(of: Data("IEND".utf8)) == nil }
        // Some writers pad after the marker: it only has to be in the last bytes.
        return bytes.range(of: Data([0xFF, 0xD9])) == nil
    }

    /// The picture with no transparency: drawn **once, here, on white**, so the photo, the original and what Ajustar shows are the
    /// same pixels (a PNG's clear corners would otherwise come out black in one and whatever the encoder chose in the other).
    static func flattenedOnWhite(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        return context.makeImage()
    }
}
