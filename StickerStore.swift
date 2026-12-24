import ImageIO
import UIKit

/// The user's own stickers, kept as small PNG files inside the keyboard's storage.
final class StickerStore {
    static let limit = 80
    private let folder: URL
    private(set) var files: [URL] = []

    init() {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("stickers", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
    }

    private func reload() {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        files = all.filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Nil on success, otherwise what to tell the user.
    func addFromPasteboard() -> String? {
        guard files.count < Self.limit else { return "وصلت لأقصى عدد: \(Self.limit) استيكر" }
        let types = ["public.png", "org.webmproject.webp", "public.heic", "public.jpeg", "com.compuserve.gif", "public.tiff"]
        let board = UIPasteboard.general
        // Reading the file data and shrinking it avoids decoding a full photo in the keyboard's small memory.
        guard let data = types.lazy.compactMap({ board.data(forPasteboardType: $0) }).first,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = Self.shrink(source, to: 512), let png = image.pngData() else {
            return "مفيش صورة منسوخة. انسخ صورة الأول، وبعدها اضغط هنا"
        }
        let name = String(format: "%013.0f.png", Date().timeIntervalSince1970 * 1000)
        do { try png.write(to: folder.appendingPathComponent(name), options: .atomic) } catch { return "الحفظ فشل، جرّب تاني" }
        reload()
        return nil
    }

    func thumbnail(_ url: URL) -> UIImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { Self.shrink($0, to: 200) }
    }

    func copy(_ url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        UIPasteboard.general.setData(data, forPasteboardType: "public.png")
        return true
    }

    func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        reload()
    }

    private static func shrink(_ source: CGImageSource, to side: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
