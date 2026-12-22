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
    /// Returns true when the folder at this standardized path is a repository root (contains .git etc.).
    public var isRepositoryRoot: @Sendable (String) -> Bool

    // Precomputed standardized paths, so per-item checks are plain string comparisons.
    let homePath: String
    let rootPath: String?
    let libraryPath: String
    let mobileDocumentsPath: String

    public init(home: URL, root: URL? = nil, isRepositoryRoot: @escaping @Sendable (String) -> Bool = { _ in false }) {
        self.home = home.standardizedFileURL
        self.root = root?.standardizedFileURL
        self.isRepositoryRoot = isRepositoryRoot
        homePath = self.home.path
        rootPath = self.root?.path
        libraryPath = (homePath as NSString).appendingPathComponent("Library")
        mobileDocumentsPath = (libraryPath as NSString).appendingPathComponent("Mobile Documents")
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
        rejection(for: item, context: context, memo: nil)
    }

    /// `memo` caches verdicts that depend only on an item's folder, which most items share;
    /// pass one per filtering run (it assumes these settings and context don't change).
    public func rejection(for item: FileItem, context: FilterContext, memo: FolderVerdictMemo?) -> FilterReason? {
        let category = item.category
        if !categories.isEmpty && !categories.contains(category) { return .category }
        if hideCode && category == .code && !categories.contains(.code) { return .code }
        if hideInternal && category == .system { return .internalFile }

        // Only components below the browse root (when browsing) or home are inspected.
        let basePath = context.rootPath ?? context.homePath
        let checksName = item.path != basePath
        let parentPath = item.parentPath
        let folder = memo?.verdict(for: parentPath) { folderVerdict($0, basePath: basePath, context: context) }
            ?? folderVerdict(parentPath, basePath: basePath, context: context)

        if hideInternal && ((checksName && item.name.hasPrefix(".")) || folder.hiddenOrPackage) { return .internalFile }
        if hideDeveloperFolders && ((checksName && NoiseRules.developerFolderNames.contains(item.name)) || folder.developer) {
            return .developerFolder
        }
        if hideLibrary && context.rootPath == nil
            && item.isInside(path: context.libraryPath) && !item.isInside(path: context.mobileDocumentsPath) {
            return .library
        }
        for path in excludedPaths where item.isInside(path: path) { return .excludedFolder }
        if hideInsideRepositories && insideRepository(parentPath, context: context, memo: memo) { return .repository }
        return nil
    }

    /// Verdicts about a folder's chain of ancestors, below `basePath`.
    private func folderVerdict(_ folderPath: String, basePath: String, context: FilterContext) -> FolderVerdict {
        var verdict = FolderVerdict()
        let relative: Substring
        if PathString.isInside(folderPath, basePath) {
            relative = folderPath.dropFirst(basePath == "/" ? 1 : basePath.count + 1)
        } else {
            relative = folderPath.dropFirst()
        }
        for component in relative.split(separator: "/") {
            if component.hasPrefix(".") || NoiseRules.packageExtensions.contains(FileCategory.fileExtension(of: String(component))) {
                verdict.hiddenOrPackage = true
            }
            if NoiseRules.developerFolderNames.contains(String(component)) { verdict.developer = true }
        }
        return verdict
    }

    /// Whether `folder` is a repository root or inside one, below home. Checked last and lazily
    /// (each new folder costs file-system probes), resolved from the parent's cached answer.
    private func insideRepository(_ folder: String, context: FilterContext, memo: FolderVerdictMemo?) -> Bool {
        guard PathString.depth(folder) > PathString.depth(context.homePath) else { return false }
        if let known = memo?.repository(folder) { return known }
        let result = context.isRepositoryRoot(folder)
            || insideRepository((folder as NSString).deletingLastPathComponent, context: context, memo: memo)
        memo?.setRepository(folder, result)
        return result
    }
}

/// What a folder's ancestors imply for the files inside it.
public struct FolderVerdict: Sendable {
    var hiddenOrPackage = false
    var developer = false
}

/// Per-run cache of folder verdicts, keyed by folder path. Thread-safe.
public final class FolderVerdictMemo: @unchecked Sendable {
    private var cache: [String: FolderVerdict] = [:]
    private var repositories: [String: Bool] = [:]
    private let lock = NSLock()

    func repository(_ folder: String) -> Bool? {
        lock.lock(); defer { lock.unlock() }
        return repositories[folder]
    }

    func setRepository(_ folder: String, _ value: Bool) {
        lock.lock(); defer { lock.unlock() }
        repositories[folder] = value
    }

    public init() {}

    func verdict(for folder: String, compute: (String) -> FolderVerdict) -> FolderVerdict {
        lock.lock()
        if let hit = cache[folder] { lock.unlock(); return hit }
        lock.unlock()
        let verdict = compute(folder)
        lock.lock()
        cache[folder] = verdict
        lock.unlock()
        return verdict
    }
}

/// Thread-safe, cached check for "is this folder a code repository root".
public final class RepositoryDetector: @unchecked Sendable {
    private var cache: [String: (Bool, TimeInterval)] = [:]
    private let ttl: TimeInterval
    private let lock = NSLock()
    private let fileManager = FileManager.default

    public init(ttl: TimeInterval = 30) { self.ttl = ttl }

    public func isRepositoryRoot(_ folder: URL) -> Bool { isRepositoryRoot(folder.path) }

    public func isRepositoryRoot(_ key: String) -> Bool {
        lock.lock()
        let now = ProcessInfo.processInfo.systemUptime
        if let hit = cache[key], now - hit.1 < ttl { lock.unlock(); return hit.0 }
        lock.unlock()
        // access(2) directly: far cheaper than FileManager for thousands of probes.
        let result = NoiseRules.repositoryMarkers.contains { marker in
            (key + "/" + marker).withCString { access($0, F_OK) == 0 }
        }
        lock.lock()
        if cache.count >= 50000 { cache.removeAll() }
        cache[key] = (result, now)
        lock.unlock()
        return result
    }
}
