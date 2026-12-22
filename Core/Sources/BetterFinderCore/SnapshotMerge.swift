import Foundation

/// Combines Spotlight results with direct folder reads of authorized locations.
public enum SnapshotMerge {
    /// Spotlight's entry wins for any path both report (it carries open and download dates);
    /// the supplement only adds files Spotlight has not indexed yet. The supplement must never
    /// carry an opened date: opens are only ever taken from Spotlight.
    public static func merge(spotlight: [FileItem], supplement: [FileItem]) -> [FileItem] {
        let candidates = supplement.filter { $0.lastOpened == nil }
        guard !candidates.isEmpty else { return spotlight }
        // Find which candidates Spotlight already has without hashing all of its paths (this runs on
        // every live update): a path length the candidates don't share rules an item out cheaply.
        let candidatePaths = Set(candidates.map(\.path))
        let lengths = Set(candidatePaths.map(\.utf8.count))
        var known = Set<String>()
        for item in spotlight where lengths.contains(item.path.utf8.count) && candidatePaths.contains(item.path) {
            known.insert(item.path)
        }
        let extras = candidates.filter { !known.contains($0.path) }
        // Usually Spotlight already has every supplemented file: share its array instead of copying.
        return extras.isEmpty ? spotlight : spotlight + extras
    }

    /// Removes items inside locations the user has revoked access to.
    public static func removing(_ items: [FileItem], under revoked: [URL]) -> [FileItem] {
        guard !revoked.isEmpty else { return items }
        let paths = revoked.map { $0.standardizedFileURL.path }
        return items.filter { item in !paths.contains { item.isInside(path: $0) } }
    }
}
