import AppKit
import ImageIO

/// Pictures in documents, kept to a size a preview can afford. A small file can claim gigabytes of
/// pixels, and a document can hold hundreds of large photos.
enum PreviewImage {
    /// Pictures up to this many pixels are used as they are.
    static let plainPixels = 4_000_000
    /// Larger ones than this aren't shown.
    static let maxPixels = 200_000_000
    /// The width kept, in pixels: twice the widest a preview shows.
    static let keptWidth = 1280

    static func load(_ url: URL, maxBytes: Int) -> NSImage? {
        guard let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize, size <= maxBytes else { return nil }
        return make(CGImageSourceCreateWithURL(url as CFURL, nil)) { NSImage(contentsOf: url) }
    }

    static func load(_ data: Data) -> NSImage? {
        make(CGImageSourceCreateWithData(data as CFData, nil)) { NSImage(data: data) }
    }

    private static func make(_ source: CGImageSource?, plain: () -> NSImage?) -> NSImage? {
        // Not a bitmap (SVG, PDF): AppKit draws those at the size they are shown.
        guard let source, let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int else { return usable(plain()) }
        let (pixels, overflow) = width.multipliedReportingOverflow(by: height)
        guard width > 0, height > 0, !overflow, pixels <= maxPixels else { return nil }
        guard pixels > plainPixels else { return usable(plain()) }
        guard let size = usable(plain())?.size else { return nil }
        // Decoded smaller, and only when it is first drawn.
        let scale = min(1, Double(keptWidth) / Double(min(width, height)))
        let thumbnail = Thumbnail(source: source, maxPixelSize: min(8192, max(1, Int(Double(max(width, height)) * scale))))
        return NSImage(size: size, flipped: false) { rect in
            guard let image = thumbnail.image, let context = NSGraphicsContext.current?.cgContext else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: rect)
            return true
        }
    }

    private static func usable(_ image: NSImage?) -> NSImage? {
        guard let image, image.size.width > 0, image.size.height > 0, image.size.width.isFinite, image.size.height.isFinite else { return nil }
        return image
    }

    private final class Thumbnail: @unchecked Sendable {
        private let source: CGImageSource
        private let maxPixelSize: Int
        private let lock = NSLock()
        private var made: CGImage??

        init(source: CGImageSource, maxPixelSize: Int) {
            self.source = source
            self.maxPixelSize = maxPixelSize
        }

        var image: CGImage? {
            lock.withLock {
                if let made { return made }
                let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                ] as CFDictionary)
                made = .some(image)
                return image
            }
        }
    }
}
