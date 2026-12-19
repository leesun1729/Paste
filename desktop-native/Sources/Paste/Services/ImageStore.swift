import AppKit
import ImageIO
import UniformTypeIdentifiers

// MARK: - Storage locations

enum StoragePaths {
    static let root: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Paste", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let imagesDirectory: URL = {
        let dir = root.appendingPathComponent("Images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let thumbnailsDirectory: URL = {
        let dir = root.appendingPathComponent("Thumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let itemsFile: URL = root.appendingPathComponent("items.json")
}

// MARK: - Image store

/// Stores clipboard images on disk (Application Support) and provides cached full images & thumbnails.
final class ImageStore {
    static let shared = ImageStore()

    struct SavedImage {
        let file: String
        let width: Int
        let height: Int
        let byteCount: Int
        let hash: String
    }

    private let imagesDir = StoragePaths.imagesDirectory
    private let thumbsDir = StoragePaths.thumbnailsDirectory
    private let imageCache = NSCache<NSString, NSImage>()
    private let thumbCache = NSCache<NSString, NSImage>()

    private init() {
        imageCache.totalCostLimit = 256 * 1024 * 1024
        thumbCache.totalCostLimit = 128 * 1024 * 1024
        try? FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: thumbsDir, withIntermediateDirectories: true)
    }

    // MARK: URLs

    func url(for file: String) -> URL {
        imagesDir.appendingPathComponent(file)
    }

    func exists(_ file: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: file).path)
    }

    // MARK: Saving

    /// Converts and stores an NSImage coming from the pasteboard.
    func save(image nsImage: NSImage) -> SavedImage? {
        guard let cg = cgImage(from: nsImage) else { return nil }
        return save(cgImage: cg)
    }

    /// Stores image data coming from the legacy UserDefaults format.
    func save(legacyData data: Data) -> SavedImage? {
        guard let image = NSImage(data: data) else { return nil }
        return save(image: image)
    }

    func save(cgImage original: CGImage) -> SavedImage? {
        let cg = downscaledIfNeeded(original, maxDimension: 2560)
        let usePNG = hasAlpha(cg)
        let ext = usePNG ? "png" : "jpg"
        let type = usePNG ? UTType.png.identifier : UTType.jpeg.identifier

        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { return nil }
        var props: [CFString: Any] = [:]
        if !usePNG {
            props[kCGImageDestinationLossyCompressionQuality] = 0.86
        }
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }

        let file = UUID().uuidString + "." + ext
        let url = imagesDir.appendingPathComponent(file)
        do {
            try (data as Data).write(to: url, options: .atomic)
        } catch {
            return nil
        }

        let nsImage = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        imageCache.setObject(nsImage, forKey: file as NSString)
        return SavedImage(
            file: file,
            width: cg.width,
            height: cg.height,
            byteCount: data.length,
            hash: ClipboardItem.sha256(data as Data)
        )
    }

    /// Writes raw image bytes (used by backup import). Returns the file name if valid.
    func writeImportedImage(fileName: String, data: Data) -> String? {
        // Guard against path traversal
        let safeName = (fileName as NSString).lastPathComponent
        guard !safeName.isEmpty, safeName != ".", safeName != ".." else { return nil }
        let url = imagesDir.appendingPathComponent(safeName)
        do {
            try data.write(to: url, options: .atomic)
            return safeName
        } catch {
            return nil
        }
    }

    private func cgImage(from image: NSImage) -> CGImage? {
        var rect = CGRect(origin: .zero, size: image.size)
        if let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
            return cg
        }
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.cgImage
    }

    private func hasAlpha(_ cg: CGImage) -> Bool {
        switch cg.alphaInfo {
        case .premultipliedFirst, .premultipliedLast, .first, .last:
            return true
        default:
            return false
        }
    }

    private func downscaledIfNeeded(_ cg: CGImage, maxDimension: CGFloat) -> CGImage {
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let longest = max(w, h)
        guard longest > maxDimension else { return cg }
        let scale = maxDimension / longest
        let nw = max(1, Int((w * scale).rounded()))
        let nh = max(1, Int((h * scale).rounded()))
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return cg }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return ctx.makeImage() ?? cg
    }

    // MARK: Loading

    func image(for file: String) -> NSImage? {
        guard !file.isEmpty else { return nil }
        if let cached = imageCache.object(forKey: file as NSString) { return cached }
        let url = url(for: file)
        guard let image = NSImage(contentsOf: url) else { return nil }
        imageCache.setObject(image, forKey: file as NSString)
        return image
    }

    /// Returns a downscaled thumbnail (cached both in memory and on disk).
    func thumbnail(for file: String, maxPixel: CGFloat = 320) -> NSImage? {
        guard !file.isEmpty else { return nil }
        let key = "\(file)@\(Int(maxPixel))" as NSString
        if let cached = thumbCache.object(forKey: key) { return cached }

        let sourceURL = url(for: file)
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
            return image(for: file)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return image(for: file)
        }
        let thumb = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        thumbCache.setObject(thumb, forKey: key)
        return thumb
    }

    // MARK: Deleting / maintenance

    func delete(file: String) {
        guard !file.isEmpty else { return }
        try? FileManager.default.removeItem(at: url(for: file))
        imageCache.removeObject(forKey: file as NSString)
        for maxPixel in [160, 320, 640] {
            thumbCache.removeObject(forKey: "\(file)@\(maxPixel)" as NSString)
        }
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: imagesDir)
        try? FileManager.default.removeItem(at: thumbsDir)
        try? FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: thumbsDir, withIntermediateDirectories: true)
        imageCache.removeAllObjects()
        thumbCache.removeAllObjects()
    }

    /// Removes image files that no longer belong to any stored item.
    func pruneOrphans(keeping: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: imagesDir.path) else { return }
        for name in files where !keeping.contains(name) {
            try? FileManager.default.removeItem(at: imagesDir.appendingPathComponent(name))
        }
        if let thumbs = try? FileManager.default.contentsOfDirectory(atPath: thumbsDir.path) {
            for name in thumbs { try? FileManager.default.removeItem(at: thumbsDir.appendingPathComponent(name)) }
        }
    }

    func data(for file: String) -> Data? {
        try? Data(contentsOf: url(for: file))
    }

    func totalBytes() -> Int64 {
        var total: Int64 = 0
        for dir in [imagesDir, thumbsDir] {
            if let enumerator = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) {
                for case let url as URL in enumerator {
                    if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        total += Int64(size)
                    }
                }
            }
        }
        if let size = try? StoragePaths.itemsFile.resourceValues(forKeys: [.fileSizeKey]).fileSize {
            total += Int64(size)
        }
        return total
    }

    func formattedTotalBytes() -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: totalBytes())
    }
}
