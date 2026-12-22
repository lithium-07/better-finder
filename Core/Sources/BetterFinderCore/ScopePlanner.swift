import Foundation

/// Narrows Spotlight's search scope for folder-only searches without changing what matches.
///
/// `in:term` keeps items whose parent path contains `term`. When `term` has no "/" and matches no
/// part of the scope's own path, such an item must sit inside a folder whose *name* contains `term`, so
/// searching inside those folders finds exactly the same items as searching the whole scope
/// (for the home folder, ~1M items).
public enum ScopePlanner {
    /// The term to look folders up by, or nil when the normal scope must be used.
    public static func folderTerm(for query: SearchQuery, scope: URL) -> String? {
        guard query.terms.isEmpty, query.categories.isEmpty, query.extensions.isEmpty,
              let term = query.folders.first, !term.contains("/") else { return nil }
        let scopeComponents = scope.standardizedFileURL.path.split(separator: "/").map(String.init)
        if scopeComponents.contains(where: { $0.localizedStandardContains(term) }) { return nil }
        return term
    }

    /// Folders not inside another folder of the list, sorted by path.
    public static func topmost(_ paths: [String]) -> [String] {
        var kept: [String] = []
        for path in paths.sorted() where !kept.contains(where: { PathString.isInside(path, $0) }) {
            kept.append(path)
        }
        return kept
    }
}
