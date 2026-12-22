import AppKit
import BetterFinderCore

@MainActor
final class IconCache {
    static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()

    func icon(for item: FileItem) -> NSImage {
        let ext = FileCategory.fileExtension(of: item.name)
        // Folders and apps can have custom icons; plain files share one icon per extension.
        let key = (item.isDirectory || ext.isEmpty ? item.path : "ext:" + ext) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let image = NSWorkspace.shared.icon(forFile: item.path)
        image.size = NSSize(width: 32, height: 32)
        cache.setObject(image, forKey: key)
        return image
    }
}
