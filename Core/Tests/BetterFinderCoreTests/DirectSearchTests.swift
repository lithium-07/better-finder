import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct DirectSearchTests {
    @Test func findsMatchesByNameWithoutSpotlight() throws {
        let s = try Sandbox()
        try s.file("drive/Invoices/invoice-march.pdf")
        try s.file("drive/Invoices/old/invoice-jan.pdf")
        try s.file("drive/notes.txt")
        try s.file("drive/.hidden/invoice-secret.pdf")
        try s.file("drive/Photos.photoslibrary/invoice-inside-bundle.pdf")
        let result = DirectSearch.run(SearchQuery("invoice"), in: s.root.appendingPathComponent("drive"), limit: 100)
        #expect(result.items.map(\.name).sorted() == ["Invoices", "invoice-jan.pdf", "invoice-march.pdf"])  // folders match by name too
        #expect(!result.truncated)
    }

    @Test func operatorsApply() throws {
        let s = try Sandbox()
        try s.file("drive/a/report.pdf")
        try s.file("drive/b/report.docx")
        let result = DirectSearch.run(SearchQuery("report kind:pdf in:a"), in: s.root.appendingPathComponent("drive"), limit: 100)
        #expect(result.items.map(\.name) == ["report.pdf"])
    }

    @Test func stopsAtTheLimit() throws {
        let s = try Sandbox()
        for i in 0..<30 { try s.file("drive/f\(i).txt") }
        let result = DirectSearch.run(SearchQuery("f"), in: s.root.appendingPathComponent("drive"), limit: 10)
        #expect(result.truncated)
        #expect(result.scanned <= 10)
    }
}
