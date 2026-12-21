import Foundation

/// The search field's text, parsed. Plain words match file names; operators narrow further:
///
///     invoice kind:pdf in:downloads -draft ext:png
public struct SearchQuery: Equatable, Sendable {
    public var terms: [String] = []
    public var excluded: [String] = []
    public var categories: Set<FileCategory> = []
    public var extensions: Set<String> = []
    public var folders: [String] = []

    public init(_ text: String) {
        for token in text.split(whereSeparator: \.isWhitespace).map(String.init) {
            let lower = token.lowercased()
            if let value = lower.value(after: "kind:") {
                if let category = Self.category(for: value) { categories.insert(category) }
            } else if let value = lower.value(after: "ext:") {
                extensions.insert(value.hasPrefix(".") ? String(value.dropFirst()) : value)
            } else if let value = lower.value(after: "in:") {
                folders.append(value)
            } else if token.count > 1 && token.hasPrefix("-") {
                excluded.append(String(token.dropFirst()))
            } else {
                terms.append(token)
            }
        }
    }

    public var isEmpty: Bool {
        terms.isEmpty && excluded.isEmpty && categories.isEmpty && extensions.isEmpty && folders.isEmpty
    }

    public func matches(_ item: FileItem, spotlightMatchedTerms: Bool = false) -> Bool {
        let name = item.name
        for term in terms where !spotlightMatchedTerms && !name.localizedStandardContains(term) { return false }
        for term in excluded where name.localizedStandardContains(term) { return false }
        if !categories.isEmpty && !categories.contains(item.category) { return false }
        if !extensions.isEmpty && !extensions.contains(FileCategory.fileExtension(of: name)) { return false }
        if !folders.isEmpty {
            let parent = item.parentURL.path
            for folder in folders where !parent.localizedStandardContains(folder) { return false }
        }
        return true
    }

    static func category(for value: String) -> FileCategory? {
        let aliases: [String: FileCategory] = [
            "doc": .document, "docs": .document, "document": .document, "documents": .document, "text": .document,
            "pdf": .pdf, "pdfs": .pdf,
            "sheet": .spreadsheet, "sheets": .spreadsheet, "spreadsheet": .spreadsheet, "spreadsheets": .spreadsheet,
            "excel": .spreadsheet,
            "slides": .presentation, "deck": .presentation, "presentation": .presentation, "presentations": .presentation,
            "image": .image, "images": .image, "photo": .image, "photos": .image, "picture": .image, "pictures": .image,
            "video": .video, "videos": .video, "movie": .video, "movies": .video,
            "audio": .audio, "music": .audio, "sound": .audio,
            "archive": .archive, "archives": .archive, "zip": .archive,
            "folder": .folder, "folders": .folder, "dir": .folder,
            "code": .code, "source": .code,
            "app": .application, "apps": .application, "application": .application,
        ]
        return aliases[value]
    }
}

private extension String {
    func value(after prefix: String) -> String? {
        guard hasPrefix(prefix), count > prefix.count else { return nil }
        return String(dropFirst(prefix.count))
    }
}
