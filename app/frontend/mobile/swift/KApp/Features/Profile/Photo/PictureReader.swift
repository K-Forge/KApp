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

    /// Whether the file ends before its picture does: a JPEG that never reaches its end-of-image marker, a PNG that never reaches
    /// `IEND`. The file is mapped, not read, and walked **by its structure**, so what a camera puts after the picture (a motion
    /// photo's video, a maker's own block) does not make a good file look cut, and a thumbnail inside the EXIF, which has its own end
    /// marker, does not hide a real cut. Any other format, or a structure that is not understood, is not called cut.
    static func isCutShort(_ url: URL, type: String?) -> Bool {
        guard let type, type == UTType.jpeg.identifier || type == UTType.png.identifier,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        return type == UTType.png.identifier ? pngIsCut(data) : jpegIsCut(data)
    }

    /// Walks the JPEG's segments by their lengths to the start of the compressed data, then looks for the end marker from there: inside
    /// compressed data an `FF` is always followed by `00` or a restart marker, so the first other marker is a real one.
    static func jpegIsCut(_ data: Data) -> Bool {
        let count = data.count
        func byte(_ i: Int) -> UInt8 { data[data.startIndex + i] }
        guard count >= 4, byte(0) == 0xFF, byte(1) == 0xD8 else { return false }
        var i = 2
        while i < count {
            // A marker: FF, any fill FFs, then its code.
            guard byte(i) == 0xFF else { return false }
            while i < count, byte(i) == 0xFF { i += 1 }
            guard i < count else { return true }
            let code = byte(i)
            i += 1
            switch code {
            case 0xD9: return false                                  // the end of the image: whole
            case 0x00, 0x01, 0xD0...0xD8: continue                   // no length
            default:
                guard i + 2 <= count else { return true }
                let length = Int(byte(i)) << 8 | Int(byte(i + 1))
                guard length >= 2 else { return false }              // not understood
                // A segment that runs past the file's end: the file stops inside it.
                guard i + length <= count else { return true }
                i += length
                if code == 0xDA {
                    // Compressed data: to the next marker that is not a stuffed FF00 or a restart.
                    var found = false
                    while i + 1 < count {
                        if byte(i) == 0xFF, byte(i + 1) != 0x00, !(0xD0...0xD7).contains(byte(i + 1)), byte(i + 1) != 0xFF { found = true; break }
                        i += 1
                    }
                    if !found { return true }
                }
            }
        }
        return true
    }

    /// Walks the PNG's chunks by their lengths to `IEND`.
    static func pngIsCut(_ data: Data) -> Bool {
        let count = data.count
        func byte(_ i: Int) -> UInt8 { data[data.startIndex + i] }
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard count >= 8, (0..<8).allSatisfy({ byte($0) == signature[$0] }) else { return false }
        var i = 8
        while i + 8 <= count {
            let length = Int(byte(i)) << 24 | Int(byte(i + 1)) << 16 | Int(byte(i + 2)) << 8 | Int(byte(i + 3))
            let isEnd = byte(i + 4) == 0x49 && byte(i + 5) == 0x45 && byte(i + 6) == 0x4E && byte(i + 7) == 0x44
            if isEnd { return false }
            // Length, type, data, CRC: a length that runs past the file means the file stops inside the chunk.
            let next = i + 12 + length
            guard length >= 0, next <= count else { return true }
            i = next
        }
        return true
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
