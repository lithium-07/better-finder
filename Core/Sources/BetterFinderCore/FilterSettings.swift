import Foundation

/// Folders that only matter to tools, never to people looking for their files.
public enum NoiseRules {
    public static let developerFolderNames: Set<String> = [
        "node_modules", "bower_components", "jspm_packages", "__pycache__", "venv", ".venv", "site-packages",
        "build", "dist", "target", "DerivedData", "Pods", "Carthage", "vendor", "coverage", ".build", ".swiftpm",
        ".git", ".svn", ".hg", ".idea", ".vscode", ".next", ".nuxt", ".cache", ".gradle", ".pytest_cache",
        ".mypy_cache", ".tox", ".terraform", ".parcel-cache", ".turbo", "xcuserdata",
    ]

    /// Bundles whose *contents* are implementation details.
    public static let packageExtensions: Set<String> = [
        "app", "photoslibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle", "xcodeproj", "xcworkspace",
        "xcassets", "bundle", "framework", "plugin", "kext", "appex", "lproj", "pages", "numbers", "key",
        "rtfd", "sparsebundle", "photolibrary", "aplibrary", "logicx", "band",
    ]

    /// Markers that make a folder a code repository / project root.
    public static let repositoryMarkers = [".git", ".hg", ".svn"]
}

public enum TimeRange: String, CaseIterable, Codable, Identifiable, Sendable {
    case today, week, month, quarter, year, any
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .today: "Today"
        case .week: "Last 7 days"
        case .month: "Last 30 days"
        case .quarter: "Last 90 days"
        case .year: "Last year"
        case .any: "Any time"
        }
    }

    public func cutoff(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        switch self {
        case .today: calendar.startOfDay(for: now)
        case .week: calendar.date(byAdding: .day, value: -7, to: now)
        case .month: calendar.date(byAdding: .day, value: -30, to: now)
        case .quarter: calendar.date(byAdding: .day, value: -90, to: now)
        case .year: calendar.date(byAdding: .year, value: -1, to: now)
        case .any: nil
        }
    }
}

/// Everything about the environment a filter needs, injectable for tests.
public struct FilterContext: Sendable {
    public var home: URL
    /// When browsing a folder, only path components below this root are checked,
    /// so navigating *into* node_modules still shows its contents.
    public var root: URL?
    /// Returns true when the given folder is a repository root (contains .git etc.).
    public var isRepositoryRoot: @Sendable (URL) -> Bool

    public init(home: URL, root: URL? = nil, isRepositoryRoot: @escaping @Sendable (URL) -> Bool = { _ in false }) {
        self.home = home.standardizedFileURL
        self.root = root?.standardizedFileURL
        self.isRepositoryRoot = isRepositoryRoot
    }
}

/// Which filter hid an item; used for diagnostics and the "hidden by filters" breakdown.
public enum FilterReason: String, CaseIterable, Codable, Sendable {
    case category, code, internalFile, developerFolder, library, excludedFolder, repository

    public var title: String {
        switch self {
        case .category: "Category chips"
        case .code: "Code files"
        case .internalFile: "Hidden & internal"
        case .developerFolder: "Developer folders"
        case .library: "~/Library"
        case .excludedFolder: "Excluded folders"
        case .repository: "Inside code repositories"
        }
    }
}

/// The user's noise filters. Persisted between launches.
public struct FilterSettings: Codable, Equatable, Sendable {
    /// Selected category chips; empty means "all categories".
    public var categories: Set<FileCategory> = []
    public var hideCode = true
    /// Hidden dotfiles, system/temporary files, and the insides of bundles.
    public var hideInternal = true
    public var hideDeveloperFolders = true
    public var hideInsideRepositories = true
    public var hideLibrary = true
    public var searchContents = false
    /// In Recents, fold folders with a burst of activity into one row (see `BurstGrouping`).
    public var collapseBursts = true
    public var timeRange: TimeRange = .month
    public var excludedPaths: [String] = []

    public init() {}

    // Decode field by field so settings saved by older versions (missing newer keys) still load.
    private enum CodingKeys: String, CodingKey {
        case categories, hideCode, hideInternal, hideDeveloperFolders, hideInsideRepositories, hideLibrary
        case searchContents, collapseBursts, timeRange, excludedPaths
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FilterSettings()
        categories = (try? c.decodeIfPresent(Set<FileCategory>.self, forKey: .categories)) ?? d.categories
        hideCode = (try? c.decodeIfPresent(Bool.self, forKey: .hideCode)) ?? d.hideCode
        hideInternal = (try? c.decodeIfPresent(Bool.self, forKey: .hideInternal)) ?? d.hideInternal
        hideDeveloperFolders = (try? c.decodeIfPresent(Bool.self, forKey: .hideDeveloperFolders)) ?? d.hideDeveloperFolders
        hideInsideRepositories = (try? c.decodeIfPresent(Bool.self, forKey: .hideInsideRepositories)) ?? d.hideInsideRepositories
        hideLibrary = (try? c.decodeIfPresent(Bool.self, forKey: .hideLibrary)) ?? d.hideLibrary
        searchContents = (try? c.decodeIfPresent(Bool.self, forKey: .searchContents)) ?? d.searchContents
        collapseBursts = (try? c.decodeIfPresent(Bool.self, forKey: .collapseBursts)) ?? d.collapseBursts
        timeRange = (try? c.decodeIfPresent(TimeRange.self, forKey: .timeRange)) ?? d.timeRange
        excludedPaths = (try? c.decodeIfPresent([String].self, forKey: .excludedPaths)) ?? d.excludedPaths
    }

    public func adjusted(for query: SearchQuery, browsing: Bool, peek: Bool) -> Self {
        var result = self
        if peek || browsing || !query.isEmpty {
            result.hideInsideRepositories = false
            result.hideCode = false
        }
        if peek || !query.folders.isEmpty || query.categories.contains(.code) {
            result.hideDeveloperFolders = false
        }
        if peek {
            result.hideLibrary = false
            result.hideInternal = false
            result.categories = []
        } else if !query.categories.isEmpty || !query.extensions.isEmpty {
            result.categories = []
        }
        return result
    }

    public func allows(_ item: FileItem, context: FilterContext) -> Bool {
        rejection(for: item, context: context) == nil
    }

    /// Why `item` is hidden, or nil when it is shown.
    public func rejection(for item: FileItem, context: FilterContext) -> FilterReason? {
        let category = item.category
        if !categories.isEmpty && !categories.contains(category) { return .category }

        if hideCode && category == .code && !categories.contains(.code) { return .code }
        if hideInternal && category == .system { return .internalFile }

        // Components to inspect: below the browse root if browsing, otherwise below home.
        let base = context.root ?? context.home
        let all = item.url.pathComponents
        let baseCount = item.url.isInside(base) ? base.pathComponents.count : 1
        let relative = Array(all.dropFirst(baseCount))
        let ancestors = relative.dropLast()

        if hideInternal {
            if relative.contains(where: { $0.hasPrefix(".") }) { return .internalFile }
            if ancestors.contains(where: { NoiseRules.packageExtensions.contains(FileCategory.fileExtension(of: $0)) }) {
                return .internalFile
            }
        }

        if hideDeveloperFolders {
            // In a browse context the item itself is a developer folder name → hide it too.
            if relative.contains(where: { NoiseRules.developerFolderNames.contains($0) }) { return .developerFolder }
        }

        if hideLibrary && context.root == nil {
            let library = context.home.appendingPathComponent("Library")
            let mobileDocuments = library.appendingPathComponent("Mobile Documents")
            if item.url.isInside(library) && !item.url.isInside(mobileDocuments) { return .library }
        }

        for path in excludedPaths where item.url.isInside(URL(fileURLWithPath: path)) {
            return .excludedFolder
        }

        if hideInsideRepositories && isInsideRepository(item, context: context) { return .repository }

        return nil
    }

    private func isInsideRepository(_ item: FileItem, context: FilterContext) -> Bool {
        var folder = item.parentURL
        let stop = context.home.pathComponents.count
        while folder.pathComponents.count > stop {
            if context.isRepositoryRoot(folder) { return true }
            folder = folder.deletingLastPathComponent()
        }
        return false
    }
}

/// Thread-safe, cached check for "is this folder a code repository root".
public final class RepositoryDetector: @unchecked Sendable {
    private var cache: [String: (Bool, TimeInterval)] = [:]
    private let ttl: TimeInterval
    private let lock = NSLock()
    private let fileManager = FileManager.default

    public init(ttl: TimeInterval = 30) { self.ttl = ttl }

    public func isRepositoryRoot(_ folder: URL) -> Bool {
        let key = folder.path
        lock.lock()
        let now = ProcessInfo.processInfo.systemUptime
        if let hit = cache[key], now - hit.1 < ttl { lock.unlock(); return hit.0 }
        lock.unlock()
        let result = NoiseRules.repositoryMarkers.contains {
            fileManager.fileExists(atPath: folder.appendingPathComponent($0).path)
        }
        lock.lock()
        if cache.count >= 50000 { cache.removeAll() }
        cache[key] = (result, now)
        lock.unlock()
        return result
    }
}
