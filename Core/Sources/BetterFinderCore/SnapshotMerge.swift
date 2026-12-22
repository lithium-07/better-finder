import Foundation

/// Combines Spotlight results with direct folder reads of authorized locations.
public enum SnapshotMerge {
    /// Spotlight's entry wins for any path both report (it carries open and download dates);
    /// the supplement only adds files Spotlight has not indexed yet. The supplement must never
    /// carry an opened date: opens are only ever taken from Spotlight.
    public static func merge(spotlight: [FileItem], supplement: [FileItem]) -> [FileItem] {
        guard !supplement.isEmpty else { return spotlight }
        let known = Set(spotlight.map(\.path))
        return spotlight + supplement.filter { !known.contains($0.path) && $0.lastOpened == nil }
    }

    /// Removes items inside locations the user has revoked access to.
    public static func removing(_ items: [FileItem], under revoked: [URL]) -> [FileItem] {
        guard !revoked.isEmpty else { return items }
        let paths = revoked.map { $0.standardizedFileURL.path }
        return items.filter { item in !paths.contains { item.isInside(path: $0) } }
    }
}
