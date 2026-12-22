import BetterFinderCore
import CoreServices
import Foundation

/// Picks the folders a Spotlight search runs in (see `ScopePlanner`).
enum SpotlightScopes {
    /// Above this many matching folders, a scoped search is no cheaper; use the full scope.
    static let maxFolders = 500

    /// Blocking (runs a synchronous Spotlight query); call off the main thread.
    /// Returns an empty array when no folder can contain a match.
    static func resolve(_ query: SearchQuery, in scope: URL) -> [URL] {
        guard let term = ScopePlanner.folderTerm(for: query, scope: scope),
              let lookup = MDQueryCreate(kCFAllocatorDefault, SpotlightQueries.folders(named: term) as CFString, nil, nil)
        else { return [scope] }
        MDQuerySetSearchScope(lookup, [scope.path] as CFArray, 0)
        guard MDQueryExecute(lookup, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [scope] }
        var paths: [String] = []
        for index in 0..<MDQueryGetResultCount(lookup) {
            guard let raw = MDQueryGetResultAtIndex(lookup, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            if let path = MDItemCopyAttribute(item, kMDItemPath) as? String { paths.append(path) }
        }
        // Spotlight indexes the contents of home's top-level folders (Downloads, Documents…) but
        // does not return those folders themselves, so add matching direct children by name.
        if let children = try? FileManager.default.contentsOfDirectory(atPath: scope.path) {
            for name in children where name.localizedStandardContains(term) {
                var isDirectory: ObjCBool = false
                let path = (scope.path as NSString).appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue {
                    paths.append(path)
                }
            }
        }
        let folders = ScopePlanner.topmost(paths)
        return folders.count > maxFolders ? [scope] : folders.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}
