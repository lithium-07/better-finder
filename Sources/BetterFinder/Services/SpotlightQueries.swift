import BetterFinderCore
import Foundation

/// Spotlight query strings (the `mdfind` syntax).
enum SpotlightQueries {
    static func recents(_ kind: RecentsKind, since: Date?) -> String {
        guard let since else {
            return "(kMDItemFSName == \"*\")"
        }
        let seconds = max(0, Int(Date().timeIntervalSince(since)))
        return kind.spotlightKeys.map { "(\($0) >= $time.now(-\(seconds)))" }.joined(separator: " || ")
    }

    /// The name-like parts of a search go to Spotlight; the rest is applied locally.
    static func search(_ query: SearchQuery, contents: Bool) -> String {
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
        if parts.isEmpty { parts.append("(kMDItemFSName == \"*\")") }
        return parts.joined(separator: " && ")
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
