import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct MergeTests {
    let now = Date()

    @Test func addsUnindexedFilesAndKeepsSpotlightDataForIndexedOnes() {
        let indexed = item("/Users/test/Downloads/a.pdf", opened: now, added: now - 60)
        let sameOnDisk = item("/Users/test/Downloads/a.pdf", added: now - 60)
        let fresh = item("/Users/test/Downloads/b.zip", added: now)
        let merged = SnapshotMerge.merge(spotlight: [indexed], supplement: [sameOnDisk, fresh])
        #expect(merged.count == 2)
        #expect(merged.first { $0.name == "a.pdf" }?.lastOpened == now)  // Spotlight wins
        #expect(merged.contains { $0.name == "b.zip" })
    }

    @Test func supplementNeverInventsOpens() {
        let fresh = item("/Users/test/Downloads/b.zip", added: now)
        #expect(SnapshotMerge.merge(spotlight: [], supplement: [fresh]).allSatisfy { $0.lastOpened == nil })
    }

    @Test func dropsItemsUnderRevokedLocations() {
        let items = [item("/Users/test/Downloads/a.pdf"), item("/Users/test/Documents/b.pdf")]
        let kept = SnapshotMerge.removing(items, under: [URL(fileURLWithPath: "/Users/test/Downloads")])
        #expect(kept.map(\.name) == ["b.pdf"])
    }
}
