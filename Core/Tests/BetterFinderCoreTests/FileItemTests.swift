import Foundation
import Testing
@testable import BetterFinderCore

@Suite struct FileItemTests {
    private func item(_ path: String, directory: Bool = false, size: Int64? = nil, modified: Date? = nil) -> FileItem {
        FileItem(url: URL(fileURLWithPath: path), isDirectory: directory, isPackage: false, size: size,
                 created: nil, modified: modified, lastOpened: nil, added: nil, downloaded: nil, whereFrom: nil)
    }

    @Test func missingValuesStayMissing() {
        let a = item("/Users/me/a.pdf")
        #expect(a.size == nil && a.created == nil && a.modified == nil && a.lastOpened == nil)
        #expect(a.added == nil && a.downloaded == nil && a.whereFrom == nil)
        let date = Date(timeIntervalSinceReferenceDate: 123_456.5)
        let b = item("/Users/me/b.pdf", size: 0, modified: date)
        #expect(b.size == 0)
        #expect(b.modified == date)
    }

    @Test func equalItemsHashEqually() {
        // Missing dates must not break equality (a NaN marker would).
        #expect(item("/Users/me/a.pdf") == item("/Users/me/a.pdf"))
        #expect(Set([item("/Users/me/a.pdf"), item("/Users/me/a.pdf")]).count == 1)
        #expect(item("/Users/me/a.pdf") != item("/Users/me/a.pdf", size: 1))
    }

    @Test func parentPaths() {
        #expect(item("/Users/me/Downloads/a.pdf").parentPath == "/Users/me/Downloads")
        #expect(item("/a.txt").parentPath == "/")
        #expect(item("/").parentPath == "/")
        #expect(item("/Users/me/Ünïcode folder/ß.txt").parentPath == "/Users/me/Ünïcode folder")
        #expect(item("/Users/me/x/../y/a.txt").parentPath == "/Users/me/y")
    }

    @Test func urlsMatchTheItem() {
        let folder = item("/Users/me/Projects", directory: true)
        #expect(folder.url.hasDirectoryPath)
        #expect(folder.url.path == "/Users/me/Projects")
        #expect(folder.id == URL(fileURLWithPath: "/Users/me/Projects", isDirectory: true))
        #expect(item("/Users/me/a.pdf").url == URL(fileURLWithPath: "/Users/me/a.pdf", isDirectory: false))
        #expect(item("/Users/me/a.pdf").parentURL.path == "/Users/me")
    }
}

@Suite struct DirectChildTests {
    private func item(_ path: String) -> FileItem {
        FileItem(url: URL(fileURLWithPath: path), isDirectory: false, isPackage: false, size: nil,
                 created: nil, modified: nil, lastOpened: nil, added: nil, downloaded: nil, whereFrom: nil)
    }

    @Test func directChildren() {
        #expect(item("/Users/me/Downloads/a.pdf").isDirectChild(of: "/Users/me/Downloads"))
        #expect(!item("/Users/me/Downloads/x/a.pdf").isDirectChild(of: "/Users/me/Downloads"))
        #expect(!item("/Users/me/Downloads2/a.pdf").isDirectChild(of: "/Users/me/Downloads"))
        #expect(!item("/Users/me/Download/a.pdf").isDirectChild(of: "/Users/me/Downloads"))
        #expect(!item("/Users/me/Downloads").isDirectChild(of: "/Users/me/Downloads"))
        #expect(item("/a.txt").isDirectChild(of: "/"))
        #expect(!item("/a/b.txt").isDirectChild(of: "/"))
    }
}
