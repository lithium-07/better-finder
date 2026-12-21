import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct GroupingTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    func entries(_ paths: [String]) -> [(FileItem, Date)] {
        paths.enumerated().map { (item($0.element), now - Double($0.offset)) }
    }

    @Test func leavesQuietFoldersAlone() {
        let input = entries(["/Users/test/Documents/a.pdf", "/Users/test/Documents/b.pdf"])
        let out = BurstGrouping.collapse(input, home: home, threshold: 3)
        #expect(out.count == 2)
        #expect(out.allSatisfy { $0.groupCount == nil })
    }

    @Test func collapsesBusyFolderIntoOneRow() {
        let busy = (0..<10).map { "/Users/test/work/export/f\($0).csv" }
        let out = BurstGrouping.collapse(entries(busy + ["/Users/test/work/notes.md"]), home: home, threshold: 5)
        #expect(out.count == 2)
        let group = out.first { $0.groupCount != nil }
        #expect(group?.item.path == "/Users/test/work/export")
        #expect(group?.groupCount == 10)
        #expect(group?.date == now)  // latest of the burst
    }

    @Test func collapsesNestedBurstsUpward() {
        // Many subfolders, each busy → the subfolders collapse, then their shared parent does.
        var paths: [String] = []
        for d in 0..<6 { for f in 0..<6 { paths.append("/Users/test/work/run/d\(d)/f\(f).json") } }
        let out = BurstGrouping.collapse(entries(paths), home: home, threshold: 5)
        #expect(out.count == 1)
        #expect(out.first?.item.path == "/Users/test/work/run")
        #expect(out.first?.groupCount == 36)
    }

    @Test func collapsesActivitySpreadThinlyAcrossSubfolders() {
        // App data: one file in each of many subfolders; no single folder is busy on its own.
        let paths = (0..<30).map { "/Users/test/Movies/App/accounts/a\($0)/state.json" }
        let out = BurstGrouping.collapse(entries(paths), home: home, threshold: 5)
        #expect(out.count == 1)
        #expect(out.first?.item.path == "/Users/test/Movies/App/accounts")
        #expect(out.first?.groupCount == 30)
    }

    @Test func neverCollapsesHomeOrTopLevelFolders() {
        let paths = (0..<10).map { "/Users/test/Downloads/file\($0).zip" }
        let out = BurstGrouping.collapse(entries(paths), home: home, threshold: 5)
        #expect(out.count == 10)
    }
}
