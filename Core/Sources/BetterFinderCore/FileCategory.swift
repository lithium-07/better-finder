import Foundation

/// What a file *is*, from the user's point of view. Drives filter chips and noise rules.
public enum FileCategory: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case folder, document, pdf, spreadsheet, presentation, image, video, audio, archive, code, application, system, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .folder: "Folders"
        case .document: "Documents"
        case .pdf: "PDFs"
        case .spreadsheet: "Spreadsheets"
        case .presentation: "Presentations"
        case .image: "Images"
        case .video: "Videos"
        case .audio: "Audio"
        case .archive: "Archives"
        case .code: "Code"
        case .application: "Apps"
        case .system: "Internal"
        case .other: "Other"
        }
    }

    /// Singular label for the Kind column.
    public var kindLabel: String {
        switch self {
        case .folder: "Folder"
        case .document: "Document"
        case .pdf: "PDF"
        case .spreadsheet: "Spreadsheet"
        case .presentation: "Presentation"
        case .image: "Image"
        case .video: "Video"
        case .audio: "Audio"
        case .archive: "Archive"
        case .code: "Code"
        case .application: "App"
        case .system: "Internal"
        case .other: "File"
        }
    }

    public var symbol: String {
        switch self {
        case .folder: "folder"
        case .document: "doc.text"
        case .pdf: "doc.richtext"
        case .spreadsheet: "tablecells"
        case .presentation: "rectangle.on.rectangle"
        case .image: "photo"
        case .video: "film"
        case .audio: "waveform"
        case .archive: "archivebox"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .application: "app"
        case .system: "gearshape"
        case .other: "doc"
        }
    }

    /// Categories offered as filter chips, in display order.
    public static let chips: [FileCategory] = [
        .document, .pdf, .spreadsheet, .presentation, .image, .video, .audio, .archive, .folder, .code, .application,
    ]

    public static func classify(name: String, isDirectory: Bool, isPackage: Bool) -> FileCategory {
        let ext = fileExtension(of: name)
        if isDirectory && !isPackage { return .folder }
        if ext == "app" { return .application }
        if codeNames.contains(name) { return .code }
        if systemNames.contains(name) { return .system }
        if let category = byExtension[ext] { return category }
        // Dotfiles with no further extension (.gitignore, .env, .npmrc) are configuration.
        if name.hasPrefix(".") { return .system }
        return .other
    }

    /// All extensions that classify as `category` (used to build Spotlight queries for `kind:` searches).
    public static func extensions(for category: FileCategory) -> Set<String> {
        Set(byExtension.filter { $0.value == category }.map(\.key))
    }

    /// Lowercased extension; a leading dot alone (".zshrc") is not an extension.
    public static func fileExtension(of name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return name[name.index(after: dot)...].lowercased()
    }

    static let codeNames: Set<String> = [
        "Makefile", "makefile", "GNUmakefile", "Dockerfile", "Podfile", "Gemfile", "Rakefile", "Procfile",
        "Brewfile", "Vagrantfile", "Jenkinsfile", "Package.swift", "Cartfile", "CMakeLists.txt",
    ]

    static let systemNames: Set<String> = [".DS_Store", ".localized", "Icon\r", "desktop.ini", "Thumbs.db"]

    static let byExtension: [String: FileCategory] = {
        var map: [String: FileCategory] = [:]
        func add(_ category: FileCategory, _ exts: String) {
            for ext in exts.split(separator: " ") { map[String(ext)] = category }
        }
        add(.document, "txt rtf rtfd doc docx pages odt md markdown tex epub mobi")
        add(.pdf, "pdf")
        add(.spreadsheet, "xls xlsx xlsm numbers csv tsv ods")
        add(.presentation, "ppt pptx key odp")
        add(.image, "jpg jpeg png gif heic heif tif tiff bmp webp svg raw cr2 cr3 nef arw dng psd ai sketch fig ico avif")
        add(.video, "mov mp4 m4v avi mkv webm wmv flv mpg mpeg 3gp")
        add(.audio, "mp3 m4a wav aif aiff flac aac ogg opus mid midi caf")
        add(.archive, "zip rar 7z tar gz tgz bz2 xz zst dmg iso pkg")
        add(.code, """
            swift py pyi ipynb js mjs cjs ts tsx jsx java kt kts c h cc cpp cxx hpp hh m mm go rs rb php cs fs \
            sh bash zsh fish ps1 bat json jsonc yaml yml toml xml html htm css scss sass less vue svelte lua pl pm r \
            scala dart ex exs erl hrl hs clj elm sql graphql gql proto gradle cmake ini cfg conf env map lock \
            xcconfig storyboard xib pbxproj entitlements tf tfvars nix zig sol wasm
            """)
        add(.system, """
            plist db sqlite sqlite3 db-wal db-shm log tmp temp cache pid dylib so o a pyc pyo class \
            crdownload part download partial icloud swp swo bak lnk sys dll dat ds_store
            """)
        return map
    }()
}
