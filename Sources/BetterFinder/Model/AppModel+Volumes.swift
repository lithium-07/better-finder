import AppKit
import BetterFinderCore

extension AppModel {
    /// Mounted volumes other than the startup disk (external, disk images, network shares).
    static func mountedVolumes() -> [URL] {
        let keys: [URLResourceKey] = [.volumeIsRootFileSystemKey, .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        return urls.filter { url in
            let v = try? url.resourceValues(forKeys: Set(keys))
            return v?.volumeIsRootFileSystem != true && v?.volumeIsBrowsable != false
        }
    }

    func refreshVolumes() {
        volumes = Self.mountedVolumes()
        if let folder = currentFolder, !FileManager.default.fileExists(atPath: folder.path) {
            folderError = "“\(folder.lastPathComponent)” is no longer available. The drive may have been ejected."
        }
    }

    func volumeName(_ url: URL) -> String {
        (try? url.resourceValues(forKeys: [.volumeLocalizedNameKey]).volumeLocalizedName) ?? url.lastPathComponent
    }

    /// Searches outside the home folder (other drives) also walk the folder directly: many
    /// external and network volumes aren't indexed by Spotlight, which would return nothing.
    func needsDirectSearch(_ scope: URL) -> Bool {
        !scope.isInside(home)
    }

    func startDirectSearch(_ query: SearchQuery, in folder: URL, gen: Int) {
        Task.detached(priority: .userInitiated) {
            let result = DirectSearch.run(query, in: folder)
            await MainActor.run {
                guard self.generation == gen else { return }
                self.directItems = result.items
                self.directSearchNote = result.truncated
                    ? "Also searched this drive directly (stopped after \(result.scanned.formatted()) items)."
                    : "Also searched this drive directly, because Spotlight may not index it."
                self.combineSources()
            }
        }
    }
}
