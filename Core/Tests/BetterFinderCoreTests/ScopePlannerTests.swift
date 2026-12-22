import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct ScopePlannerTests {
    @Test func bareFolderSearchLooksUpMatchingFolders() {
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:downloads"), scope: home) == "downloads")
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:taxes -draft"), scope: home) == "taxes")
    }

    @Test func otherSearchesUseTheNormalScope() {
        #expect(ScopePlanner.folderTerm(for: SearchQuery("invoice in:downloads"), scope: home) == nil)
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:downloads kind:pdf"), scope: home) == nil)
        #expect(ScopePlanner.folderTerm(for: SearchQuery("taxes"), scope: home) == nil)
    }

    @Test func termsThatCouldMatchAcrossOrAboveFoldersFallBack() {
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:docs/2024"), scope: home) == nil)  // spans "/"
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:users"), scope: home) == nil)      // matches /Users
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:tes"), scope: home) == nil)        // matches "test"
    }

    @Test func keepsOnlyTopmostFolders() {
        let kept = ScopePlanner.topmost(["/Users/test/a/downloads", "/Users/test/a/downloads/old-downloads",
                                         "/Users/test/b/Downloads"])
        #expect(kept == ["/Users/test/a/downloads", "/Users/test/b/Downloads"])
    }

    @Test func folderLookupQuery() {
        #expect(SpotlightQueries.folders(named: "down\"loads")
            == "(kMDItemContentType == \"public.folder\") && (kMDItemFSName == \"*down\\\"loads*\"cd)")
    }
}

@Suite struct ScopePlannerScopeTests {
    @Test func termInTheSearchedFolderItselfFallsBack() {
        let downloads = home.appendingPathComponent("Downloads")
        #expect(ScopePlanner.folderTerm(for: SearchQuery("in:downloads"), scope: downloads) == nil)
    }
}
