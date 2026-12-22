import Foundation
import Testing
@testable import BetterFinderCore

/// The ROADMAP v0.3 fixture set, expressed as Spotlight would report it.
@Suite struct PipelineTests {
    let now = Date()
    var day: TimeInterval { 86_400 }

    var fixtures: [FileItem] {
        [
            // A PDF downloaded an hour ago and never opened.
            item("/Users/test/Downloads/statement.pdf", modified: now - 3600, created: now - 3600,
                 added: now - 3600, whereFrom: "https://bank.example/statement.pdf"),
            // An older PDF copied in today: only its "date added" is recent.
            item("/Users/test/Documents/old-control.pdf", modified: now - 90 * day, created: now - 90 * day,
                 added: now),
            item("/Users/test/Documents/projects/q3/notes/nested.txt", modified: now - 2 * day, created: now - 2 * day),
            item("/Users/test/Documents/edited.docx", modified: now - 600, created: now - 20 * day),
            item("/Users/test/Desktop/moved-here.txt", modified: now - 3 * day, created: now - 3 * day, added: now),
            item("/Users/test/code/app/main.swift", modified: now - 60, created: now - 60),
        ]
    }

    func run(_ kind: RecentsKind?, query: String = "", settings: FilterSettings = FilterSettings()) -> PipelineOutput {
        ResultsPipeline.run(PipelineInput(
            items: fixtures, kind: kind, cutoff: TimeRange.month.cutoff(now: now), query: SearchQuery(query),
            settings: settings, context: FilterContext(home: home), collapse: true, burstThreshold: 20))
    }

    func paths(_ output: PipelineOutput) -> [String] { output.entries.map(\.item.url.lastPathComponent) }

    @Test func unopenedDownloadAppearsOnceInActivityAndDownloaded() {
        #expect(paths(run(.activity)).filter { $0 == "statement.pdf" }.count == 1)
        #expect(paths(run(.downloaded)) == ["statement.pdf"])
    }

    @Test func olderControlStaysOutsideTheWindow() {
        #expect(!paths(run(.activity)).contains("old-control.pdf"))
        #expect(run(.activity).stats.outsideWindow >= 1)
    }

    @Test func nestedEditedAndMovedFilesAppear() {
        let activity = paths(run(.activity))
        #expect(activity.contains("nested.txt"))
        #expect(activity.contains("edited.docx"))
        #expect(activity.contains("moved-here.txt"))
    }

    @Test func statsAccountForEveryItem() {
        let s = run(.activity).stats
        #expect(s.received == fixtures.count)
        #expect(s.received == s.notInView + s.outsideWindow + s.notMatchingSearch + s.hidden + s.kept)
        #expect(s.hiddenByReason[.code] == 1)
    }

    @Test func searchStageIsCounted() {
        let out = run(.activity, query: "statement")
        #expect(paths(out) == ["statement.pdf"])
        #expect(out.stats.notMatchingSearch > 0)
    }

    @Test func openedNeverInfersFromModification() {
        #expect(run(.opened).entries.isEmpty)
    }
}

@Suite struct FilterReasonTests {
    @Test func reportsWhyAnItemIsHidden() {
        let s = FilterSettings()
        let ctx = FilterContext(home: home)
        #expect(s.rejection(for: item("/Users/test/a/main.swift"), context: ctx) == .code)
        #expect(s.rejection(for: item("/Users/test/.config/x.txt"), context: ctx) == .internalFile)
        #expect(s.rejection(for: item("/Users/test/a/node_modules/r/README.md"), context: ctx) == .developerFolder)
        #expect(s.rejection(for: item("/Users/test/Library/Caches/x.txt"), context: ctx) == .library)
        #expect(s.rejection(for: item("/Users/test/Documents/a.pdf"), context: ctx) == nil)
    }
}

@Suite struct SpotlightQueryTests {
    @Test func anyTimeRecentsUseAnExplicitEpochNotAWildcardName() {
        // `kMDItemFSName == "*"` matches nothing in Spotlight; never emit it.
        let q = SpotlightQueries.recents(.opened, since: nil)
        #expect(!q.contains("kMDItemFSName == \"*\""))
        #expect(q.contains("kMDItemLastUsedDate"))
    }

    @Test func operatorOnlySearchMatchesEveryItem() {
        let q = SpotlightQueries.search(SearchQuery("in:downloads"), contents: false)
        #expect(q == "(kMDItemContentTypeTree == \"public.item\")")
    }

    @Test func escapesQuotesAndWildcards() {
        let q = SpotlightQueries.search(SearchQuery("a\"b*c"), contents: false)
        #expect(q.contains("a\\\"b\\*c"))
    }
}
