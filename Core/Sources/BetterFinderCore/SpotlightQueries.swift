import Foundation

/// Spotlight query strings (the `mdfind` syntax).
public enum SpotlightQueries {
    public static func recents(_ kind: RecentsKind, since: Date?) -> String {
        // `kMDItemFSName == "*"` matches nothing, so "any time" uses the Unix epoch as the floor.
        let floor = since ?? Date(timeIntervalSince1970: 0)
        let seconds = max(0, Int(Date().timeIntervalSince(floor)))
        return kind.spotlightKeys.map { "(\($0) >= $time.now(-\(seconds)))" }.joined(separator: " || ")
    }

    /// The name-like parts of a search go to Spotlight; the rest is applied locally.
    public static func search(_ query: SearchQuery, contents: Bool) -> String {
        var parts: [String] = []
        for term in query.terms {
            let t = escape(term)
            parts.append(contents
                ? "(kMDItemFSName == \"*\(t)*\"cd || kMDItemTextContent == \"\(t)*\"cdw)"
                : "(kMDItemFSName == \"*\(t)*\"cd)")
        }
        var extensions = query.extensions
        for category in query.categories { extensions.formUnion(FileCategory.extensions(for: category)) }
        var alternatives = extensions.sorted().map { "kMDItemFSName == \"*.\(escape($0))\"c" }
        if query.categories.contains(.folder) { alternatives.append("kMDItemContentType == \"public.folder\"") }
        if query.categories.contains(.application) {
            alternatives.append("kMDItemContentType == \"com.apple.application-bundle\"")
        }
        if !alternatives.isEmpty { parts.append("(" + alternatives.joined(separator: " || ") + ")") }
        // Operator-only searches (`in:downloads`) match every item; operators apply locally.
        if parts.isEmpty { parts.append("(kMDItemContentTypeTree == \"public.item\")") }
        return parts.joined(separator: " && ")
    }

    /// Folders whose name contains `term` (case- and diacritic-insensitive).
    public static func folders(named term: String) -> String {
        "(kMDItemContentType == \"public.folder\") && (kMDItemFSName == \"*\(escape(term))*\"cd)"
    }

    private static func escape(_ s: String) -> String {
        var out = ""
        for c in s {
            if c == "\\" || c == "\"" || c == "*" { out.append("\\") }
            out.append(c)
        }
        return out
    }
}
