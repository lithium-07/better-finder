import Foundation
import Testing
@testable import BetterFinderCore

let home = URL(fileURLWithPath: "/Users/test", isDirectory: true)

func item(
    _ path: String,
    dir: Bool = false,
    package: Bool = false,
    opened: Date? = nil,
    modified: Date? = nil,
    created: Date? = nil,
    added: Date? = nil,
    downloaded: Date? = nil,
    whereFrom: String? = nil
) -> FileItem {
    FileItem(
        url: URL(fileURLWithPath: path, isDirectory: dir),
        isDirectory: dir,
        isPackage: package,
        size: 10,
        created: created,
        modified: modified,
        lastOpened: opened,
        added: added,
        downloaded: downloaded,
        whereFrom: whereFrom
    )
}

@Suite struct CategoryTests {
    @Test(arguments: [
        ("report.PDF", FileCategory.pdf),
        ("notes.docx", .document),
        ("budget.xlsx", .spreadsheet),
        ("deck.key", .presentation),
        ("photo.heic", .image),
        ("clip.mov", .video),
        ("song.mp3", .audio),
        ("backup.zip", .archive),
        ("main.swift", .code),
        ("index.tsx", .code),
        ("Makefile", .code),
        ("Dockerfile", .code),
        ("package-lock.json", .code),
        (".DS_Store", .system),
        (".gitignore", .system),
        ("Preferences.plist", .system),
        ("setup.crdownload", .system),
        ("README", .other),
    ])
    func classifiesByName(name: String, expected: FileCategory) {
        #expect(FileCategory.classify(name: name, isDirectory: false, isPackage: false) == expected)
    }

    @Test func foldersAndApps() {
        #expect(FileCategory.classify(name: "Projects", isDirectory: true, isPackage: false) == .folder)
        #expect(FileCategory.classify(name: "Safari.app", isDirectory: true, isPackage: true) == .application)
        #expect(FileCategory.classify(name: "Talk.key", isDirectory: true, isPackage: true) == .presentation)
    }
}

@Suite struct NoiseTests {
    let ctx = FilterContext(home: home)

    @Test func hidesHiddenFilesAndHiddenAncestors() {
        var s = FilterSettings()
        s.hideInternal = true
        #expect(!s.allows(item("/Users/test/.zshrc"), context: ctx))
        #expect(!s.allows(item("/Users/test/.config/app/settings.txt"), context: ctx))
        #expect(s.allows(item("/Users/test/Documents/notes.txt"), context: ctx))
        s.hideInternal = false
        #expect(s.allows(item("/Users/test/.config/app/settings.txt"), context: ctx))
    }

    @Test func hidesDeveloperFolders() {
        var s = FilterSettings()
        s.hideInternal = false
        s.hideCode = false
        s.hideDeveloperFolders = true
        #expect(!s.allows(item("/Users/test/code/app/node_modules/react/README.md"), context: ctx))
        #expect(!s.allows(item("/Users/test/code/app/build/out.txt"), context: ctx))
        #expect(s.allows(item("/Users/test/code/app/docs/README.md"), context: ctx))
    }

    @Test func hidesCodeUnlessCodeCategoryChosen() {
        var s = FilterSettings()
        s.hideCode = true
        #expect(!s.allows(item("/Users/test/code/app/main.swift"), context: ctx))
        s.categories = [.code]
        #expect(s.allows(item("/Users/test/code/app/main.swift"), context: ctx))
    }

    @Test func hidesPackageContents() {
        let s = FilterSettings()
        #expect(!s.allows(item("/Users/test/Pictures/Photos Library.photoslibrary/originals/a.jpg"), context: ctx))
        #expect(s.allows(item("/Users/test/Pictures/a.jpg"), context: ctx))
    }

    @Test func libraryHiddenButICloudDriveKept() {
        let s = FilterSettings()
        #expect(!s.allows(item("/Users/test/Library/Caches/x/file.txt"), context: ctx))
        #expect(s.allows(item("/Users/test/Library/Mobile Documents/com~apple~CloudDocs/Taxes/2025.pdf"), context: ctx))
    }

    @Test func excludedFolders() {
        var s = FilterSettings()
        s.excludedPaths = ["/Users/test/Archive"]
        #expect(!s.allows(item("/Users/test/Archive/old.pdf"), context: ctx))
        #expect(s.allows(item("/Users/test/Archived.pdf"), context: ctx))
    }

    @Test func insideRepositories() {
        var s = FilterSettings()
        s.hideCode = false
        s.hideInsideRepositories = true
        let c = FilterContext(home: home, isRepositoryRoot: { $0.path == "/Users/test/code/app" })
        #expect(!s.allows(item("/Users/test/code/app/docs/design.pdf"), context: c))
        #expect(s.allows(item("/Users/test/Documents/design.pdf"), context: c))
    }

    @Test func browseRootOnlyChecksComponentsBelowRoot() {
        let s = FilterSettings()
        let c = FilterContext(home: home, root: URL(fileURLWithPath: "/Users/test/code/app/node_modules"))
        #expect(s.allows(item("/Users/test/code/app/node_modules/react", dir: true), context: c))
        #expect(!s.allows(item("/Users/test/code/app/node_modules/.bin", dir: true), context: c))
    }

    @Test func categorySelection() {
        var s = FilterSettings()
        s.categories = [.pdf, .image]
        #expect(s.allows(item("/Users/test/a.pdf"), context: ctx))
        #expect(!s.allows(item("/Users/test/a.docx"), context: ctx))
    }
}

@Suite struct QueryTests {
    @Test func parsesOperators() {
        let q = SearchQuery("invoice kind:pdf ext:png in:downloads -draft")
        #expect(q.terms == ["invoice"])
        #expect(q.categories == [.pdf])
        #expect(q.extensions == ["png"])
        #expect(q.folders == ["downloads"])
        #expect(q.excluded == ["draft"])
    }

    @Test func matchesItems() {
        let q = SearchQuery("invoice in:downloads -draft")
        #expect(q.matches(item("/Users/test/Downloads/Invoice-March.pdf")))
        #expect(!q.matches(item("/Users/test/Downloads/invoice draft.pdf")))
        #expect(!q.matches(item("/Users/test/Documents/invoice.pdf")))
    }

    @Test func diacriticInsensitive() {
        #expect(SearchQuery("resume").matches(item("/Users/test/Résumé.pdf")))
    }

    @Test func kindAliases() {
        #expect(SearchQuery("kind:doc").categories == [.document])
        #expect(SearchQuery("kind:images").categories == [.image])
        #expect(SearchQuery("kind:sheet").categories == [.spreadsheet])
    }
}

@Suite struct RecentsTests {
    let now = Date(timeIntervalSince1970: 1_000_000)
    var day: TimeInterval { 86_400 }

    @Test func relevantDates() {
        let i = item("/Users/test/Documents/a.pdf", opened: now, modified: now - day, created: now - 2 * day)
        #expect(RecentsKind.opened.relevantDate(for: i, home: home) == now)
        #expect(RecentsKind.edited.relevantDate(for: i, home: home) == now - day)
        #expect(RecentsKind.created.relevantDate(for: i, home: home) == now - 2 * day)
        #expect(RecentsKind.activity.relevantDate(for: i, home: home) == now)
    }

    @Test func downloadsInferredFromDownloadsFolderOrWhereFrom() {
        let inDownloads = item("/Users/test/Downloads/a.zip", added: now)
        let fromWeb = item("/Users/test/Documents/b.pdf", added: now, whereFrom: "https://example.com")
        let local = item("/Users/test/Documents/c.pdf", added: now)
        #expect(RecentsKind.downloaded.relevantDate(for: inDownloads, home: home) == now)
        #expect(RecentsKind.downloaded.relevantDate(for: fromWeb, home: home) == now)
        #expect(RecentsKind.downloaded.relevantDate(for: local, home: home) == nil)
    }

    @Test func unzippedContentsAreNotDownloads() {
        let unzippedFolder = item("/Users/test/Downloads/photos", dir: true, added: now)
        let inside = item("/Users/test/Downloads/photos/IMG_1.jpg", added: now)
        #expect(RecentsKind.downloaded.relevantDate(for: unzippedFolder, home: home) == now)
        #expect(RecentsKind.downloaded.relevantDate(for: inside, home: home) == nil)
        #expect(RecentsKind.downloaded.includesFolders)
    }

    @Test func oldSavedSettingsStillDecode() throws {
        let json = #"{"hideCode":false,"timeRange":"week"}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(FilterSettings.self, from: json)
        #expect(s.hideCode == false)
        #expect(s.timeRange == .week)
        #expect(s.collapseBursts)
    }

    @Test func repositoriesHiddenByDefault() {
        #expect(FilterSettings().hideInsideRepositories)
    }

    @Test func timeRangeCutoffs() {
        let cal = Calendar(identifier: .gregorian)
        #expect(TimeRange.any.cutoff(now: now, calendar: cal) == nil)
        #expect(TimeRange.week.cutoff(now: now, calendar: cal) == cal.date(byAdding: .day, value: -7, to: now))
        #expect(TimeRange.today.cutoff(now: now, calendar: cal) == cal.startOfDay(for: now))
    }
}
