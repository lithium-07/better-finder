import Foundation
import Testing
@testable import BetterFinderCore

/// Live updates that only touch hidden files may skip the pipeline; anything else must not.
@Suite struct InvisibleChangeTests {
    let now = Date()

    func input(_ items: [FileItem] = [], kind: RecentsKind? = .activity) -> PipelineInput {
        PipelineInput(items: items, kind: kind, cutoff: TimeRange.month.cutoff(now: now), query: SearchQuery(""),
                      settings: FilterSettings(), context: FilterContext(home: home), collapse: true, burstThreshold: 20)
    }

    func change(_ old: FileItem, _ new: FileItem) -> ItemChange { ItemChange(old: old, new: new) }

    @Test func hiddenLogRewrittenIsInvisible() {
        // An internal file (inside ~/Library) rewritten again and again.
        let log = "/Users/test/Library/Logs/app.log"
        #expect(ResultsPipeline.changesAreInvisible(
            [change(item(log, modified: now - 10), item(log, modified: now))], input: input()))
        // Same for code, which is hidden by default.
        let code = "/Users/test/scratch/main.swift"
        #expect(ResultsPipeline.changesAreInvisible(
            [change(item(code, modified: now - 10), item(code, modified: now))], input: input()))
    }

    @Test func visibleFileEditedIsVisible() {
        let doc = "/Users/test/Documents/report.docx"
        #expect(!ResultsPipeline.changesAreInvisible(
            [change(item(doc, modified: now - 100), item(doc, modified: now))], input: input()))
    }

    @Test func fileEnteringTheWindowIsVisible() {
        // An old document edited now moves from "outside window" to kept.
        let doc = "/Users/test/Documents/old.docx"
        #expect(!ResultsPipeline.changesAreInvisible(
            [change(item(doc, modified: now - 90 * 86_400), item(doc, modified: now))], input: input()))
    }

    @Test func renameIsVisibleEvenWhenHidden() {
        // A path change can unshadow a supplemented item with the old path, so never skip it.
        #expect(!ResultsPipeline.changesAreInvisible(
            [change(item("/Users/test/Library/a.log", modified: now), item("/Users/test/Library/b.log", modified: now))],
            input: input()))
    }

    @Test func movingBetweenHiddenStagesOnlyAdjustsCounts() throws {
        // Hidden before, outside the window after: no row changes, but the counts move.
        let before = item("/Users/test/.hidden/report.pdf", modified: now)
        let after = item("/Users/test/.hidden/report.pdf", modified: now - 90 * 86_400)
        let delta = try #require(ResultsPipeline.invisibleDelta([change(before, after)], input: input()))
        #expect(delta.hidden == -1 && delta.outsideWindow == 1 && delta.received == 0)
        #expect(delta.hiddenByReason == [.internalFile: -1])
    }

    @Test func outcomeMatchesRun() {
        // `run` and `outcome` must agree item by item.
        let items = [
            item("/Users/test/Documents/a.pdf", modified: now),
            item("/Users/test/Library/x.plist", modified: now),
            item("/Users/test/Documents/old.pdf", modified: now - 90 * 86_400),
            item("/Users/test/Documents/never.pdf"),
        ]
        let output = ResultsPipeline.run(input(items))
        let outcomes = items.map { ResultsPipeline.outcome(of: $0, input: input(items)) }
        let keptCount = outcomes.filter { if case .kept = $0 { true } else { false } }.count
        #expect(keptCount == output.stats.kept)
        #expect(outcomes.filter { $0 == .outsideWindow }.count == output.stats.outsideWindow)
        #expect(outcomes.filter { $0 == .notInView }.count == output.stats.notInView)
        #expect(outcomes.filter { if case .hidden = $0 { true } else { false } }.count == output.stats.hidden)
    }
}

@Suite struct InvisibleDeltaTests {
    let now = Date()

    func input(_ items: [FileItem]) -> PipelineInput {
        PipelineInput(items: items, kind: .activity, cutoff: TimeRange.month.cutoff(now: now), query: SearchQuery(""),
                      settings: FilterSettings(), context: FilterContext(home: home), collapse: true, burstThreshold: 20)
    }

    /// The pattern seen in practice: an app saves ~/Library/…/state.json by writing a temporary file
    /// and renaming it over the original, which Spotlight reports as one removal and one addition.
    @Test func atomicSaveInLibraryMatchesAFullRun() throws {
        let visible = item("/Users/test/Documents/a.pdf", modified: now)
        let oldState = item("/Users/test/Library/App/state.json", modified: now - 5)
        let temp = item("/Users/test/Library/App/state.json.tmp123", modified: now - 1)
        let newState = item("/Users/test/Library/App/state.json", modified: now)
        let before = [visible, oldState, temp]
        let after = [visible, newState]
        let changes = [ItemChange(old: oldState, new: nil), ItemChange(old: temp, new: nil), ItemChange(old: nil, new: newState)]

        let delta = try #require(ResultsPipeline.invisibleDelta(changes, input: input(before)))
        let full = ResultsPipeline.run(input(after))
        let incremental = ResultsPipeline.run(input(before)).stats.applying(delta)
        #expect(incremental.received == full.stats.received)
        #expect(incremental.hidden == full.stats.hidden)
        #expect(incremental.hiddenByReason == full.stats.hiddenByReason)
        #expect(incremental.notInView == full.stats.notInView && incremental.outsideWindow == full.stats.outsideWindow)
        #expect(ResultsPipeline.run(input(before)).entries.map(\.item) == full.entries.map(\.item))
    }

    @Test func addingOrRemovingAVisibleFileIsVisible() {
        let doc = item("/Users/test/Documents/new.pdf", modified: now)
        #expect(ResultsPipeline.invisibleDelta([ItemChange(old: nil, new: doc)], input: input([])) == nil)
        #expect(ResultsPipeline.invisibleDelta([ItemChange(old: doc, new: nil)], input: input([doc])) == nil)
    }
}
