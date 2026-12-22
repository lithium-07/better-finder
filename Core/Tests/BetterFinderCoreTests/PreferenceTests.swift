import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct PreferenceTests {
    @Test func duplicatePinNamesShowTheirFolder() {
        let urls = ["/Users/test/Work/notes.md", "/Users/test/Home/notes.md", "/Users/test/Work/plan.pdf"]
            .map { URL(fileURLWithPath: $0) }
        let labels = DisplayLabels.disambiguated(urls)
        #expect(labels[urls[0]] == "notes.md — Work")
        #expect(labels[urls[1]] == "notes.md — Home")
        #expect(labels[urls[2]] == "plan.pdf")
    }

    @Test func sortPreferenceRoundTrips() throws {
        let pref = SortPreference(key: .name, ascending: true)
        let data = try JSONEncoder().encode(pref)
        #expect(try JSONDecoder().decode(SortPreference.self, from: data) == pref)
        #expect(SortPreference.recentsDefault == SortPreference(key: .date, ascending: false))
        #expect(SortPreference.folderDefault == SortPreference(key: .name, ascending: true))
    }
}

@Suite struct TitleLabelTests {
    @Test func sameTitlesGetTheirContext() {
        let labels = DisplayLabels.disambiguated(titles: [
            ("src", "app"), ("src", "web"), ("Downloads", "me"), ("report", "Projects"), ("report", "Recents · All Activity"),
        ])
        #expect(labels == ["src — app", "src — web", "Downloads", "report — Projects", "report — Recents · All Activity"])
    }

    @Test func identicalEntriesStayIdentical() {
        // Two tabs showing the same place look the same: there is nothing to tell apart.
        #expect(DisplayLabels.disambiguated(titles: [("Edited", ""), ("Edited", "")]) == ["Edited", "Edited"])
        #expect(DisplayLabels.disambiguated(titles: []).isEmpty)
    }
}
