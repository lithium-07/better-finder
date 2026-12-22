import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct RegressionTests {
    @Test func addedAloneIsNotActivity() {
        // ROADMAP v0.3: an older file copied into a folder (new "date added", old dates otherwise)
        // stays outside the window. Additions count only when they mark a download.
        let now = Date()
        let old = now - 90 * 86_400
        let copied = item("/Users/test/Documents/import.pdf", modified: old, created: old, added: now)
        #expect(RecentsKind.activity.relevantDate(for: copied, home: home) == old)
        let saved = item("/Users/test/Documents/report.pdf", modified: old, created: old, added: now,
                         whereFrom: "https://example.com/report.pdf")
        #expect(RecentsKind.activity.relevantDate(for: saved, home: home) == now)
        #expect(RecentsKind.activity.latestEvent(for: saved, home: home)?.label == "Downloaded")
    }

    @Test func downloadWinsTimestampTie() {
        let now = Date()
        let file = item("/Users/test/Downloads/ticket.pdf", modified: now, created: now, added: now)
        #expect(RecentsKind.activity.latestEvent(for: file, home: home)?.label == "Downloaded")
    }

    @Test func contentHitsRetainOperatorConstraints() {
        let q = SearchQuery("receipt kind:pdf in:downloads -draft")
        let file = item("/Users/test/Downloads/statement.pdf")
        #expect(!q.matches(file))
        #expect(q.matches(file, spotlightMatchedTerms: true))
        for path in ["Downloads/draft.pdf", "Downloads/test.jpg", "Desktop/test.pdf"] {
            #expect(!q.matches(item("/Users/test/" + path), spotlightMatchedTerms: true))
        }
    }

    @Test func explicitIntentRespectsExclusions() {
        var filters = FilterSettings()
        filters.excludedPaths = ["/Users/test/private"]
        let context = FilterContext(home: home, isRepositoryRoot: { _ in true })
        let adjusted = filters.adjusted(for: SearchQuery("kind:code"), browsing: false, peek: false)
        #expect(adjusted.allows(item("/Users/test/project/main.swift"), context: context))
        let peek = filters.adjusted(for: SearchQuery(""), browsing: false, peek: true)
        #expect(!peek.allows(item("/Users/test/private/notes.txt"), context: context))
    }

    @Test func expiresRepositoryDetection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let detector = RepositoryDetector(ttl: 0)
        #expect(!detector.isRepositoryRoot(root))
        try Data().write(to: root.appendingPathComponent(".git"))
        #expect(detector.isRepositoryRoot(root))
    }
}

@Suite struct ResultPolicyTests {
    @Test func changingSortIncludesPreviouslyHiddenRows() {
        let rows = Array(0...5000)
        #expect(ResultPolicy.page(rows, limit: 5000, by: <).last == 4999)
        #expect(ResultPolicy.page(rows, limit: 5000, by: >).first == 5000)
    }

    @Test func rejectsGroupsMixedSelectionsAndStaleURLs() {
        let file = home.appendingPathComponent("report.pdf")
        let group = home.appendingPathComponent("Exports")
        func allowed(_ urls: [URL]) -> Bool {
            ResultPolicy.permitsActions(urls, visible: [file, group], groups: [group])
        }
        #expect(allowed([file]))
        #expect(!allowed([group]))
        #expect(!allowed([file, group]))
        #expect(!allowed([home]))
        #expect(!allowed([]))
    }
}
