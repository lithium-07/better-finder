import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct CacheTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    var sample: RecentsCache {
        var cache = RecentsCache()
        cache.views["activity.month"] = [
            CachedEntry(item: item("/Users/test/Downloads/a.pdf", opened: now, added: now,
                                   whereFrom: "https://example.com/a.pdf"), date: now, groupCount: nil),
            CachedEntry(item: item("/Users/test/work/export", dir: true, modified: now), date: now, groupCount: 42),
        ]
        return cache
    }

    @Test func roundTrips() throws {
        let decoded = try #require(RecentsCache.decode(sample.encoded()))
        let entries = try #require(decoded.views["activity.month"])
        #expect(entries.count == 2)
        #expect(entries[0].item.path == "/Users/test/Downloads/a.pdf")
        #expect(entries[0].item.lastOpened == now)
        #expect(entries[0].item.category == .pdf)
        #expect(entries[1].groupCount == 42)
        #expect(entries[1].item.isBrowsableFolder)
    }

    @Test func corruptOrForeignDataIsRejected() {
        #expect(RecentsCache.decode(Data("not json".utf8)) == nil)
        #expect(RecentsCache.decode(Data()) == nil)
        var old = sample
        old.version = RecentsCache.currentVersion - 1
        #expect(RecentsCache.decode(old.encoded()) == nil)
    }

    @Test func dropsRevokedLocations() {
        let cleaned = sample.removing(under: [URL(fileURLWithPath: "/Users/test/Downloads")])
        #expect(cleaned.views["activity.month"]?.map(\.item.name) == ["export"])
    }
}
