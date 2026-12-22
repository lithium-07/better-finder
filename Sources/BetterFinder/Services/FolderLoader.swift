import BetterFinderCore
import Foundation

enum FolderLoader {
    private static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey,
        .addedToDirectoryDateKey,
    ]

    static func load(_ folder: URL) throws -> [FileItem] {
        let urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [])
        return urls.map { url in
            let v = try? url.resourceValues(forKeys: Set(keys))
            let isDirectory = v?.isDirectory ?? false
            return FileItem(
                url: url,
                isDirectory: isDirectory,
                isPackage: v?.isPackage ?? false,
                size: isDirectory ? nil : v?.fileSize.map(Int64.init),
                created: v?.creationDate,
                modified: v?.contentModificationDate,
                lastOpened: nil,
                added: v?.addedToDirectoryDate,
                downloaded: nil,
                whereFrom: nil
            )
        }
    }
}
