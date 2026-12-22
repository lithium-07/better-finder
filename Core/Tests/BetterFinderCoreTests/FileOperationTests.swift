import Foundation
import Testing
@testable import BetterFinderCore

/// Runs against a throwaway folder. Trash is faked so tests never touch the user's Trash.
final class Sandbox {
    let root: URL
    let trash: URL
    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("bf-ops-\(UUID().uuidString)")
        trash = root.appendingPathComponent("Trash")
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
    }
    deinit {
        // Restore permissions changed by tests so cleanup succeeds.
        if let all = FileManager.default.enumerator(atPath: root.path) {
            for case let rel as String in all {
                chmod(root.appendingPathComponent(rel).path, 0o755)
            }
        }
        try? FileManager.default.removeItem(at: root)
    }
    @discardableResult
    func file(_ path: String, _ text: String = "x") throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }
    func folder(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    var engine: FileOperationEngine {
        FileOperationEngine(trash: { [trash] url in
            let dest = FileNaming.unique(url.lastPathComponent, in: trash)
            try FileManager.default.moveItem(at: url, to: dest)
            return dest
        })
    }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) }
    func read(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
    func names(_ folder: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)) ?? []).sorted()
    }
}

@Suite struct FileOperationTests {
    @Test func copyNeverOverwritesAndReportsEachItem() throws {
        let s = try Sandbox()
        let a = try s.file("src/report.pdf", "new")
        try s.file("dst/report.pdf", "existing")
        let report = s.engine.run(.copy, [a], to: s.root.appendingPathComponent("dst"))
        #expect(report.results.map(\.outcome) == [.done])
        #expect(s.read("dst/report.pdf") == "existing")
        #expect(s.read("dst/report 2.pdf") == "new")
        #expect(s.exists("src/report.pdf"))
    }

    @Test func failedCopyLeavesNoPartialFileAndOtherItemsStillCopy() throws {
        let s = try Sandbox()
        let unreadable = try s.file("src/locked.txt", "secret")
        let fine = try s.file("src/fine.txt", "ok")
        chmod(unreadable.path, 0o000)
        let dst = try s.folder("dst")
        let report = s.engine.run(.copy, [unreadable, fine], to: dst)
        #expect(report.failed.count == 1)
        #expect(report.done.count == 1)
        #expect(s.names("dst") == ["fine.txt"])  // no partial or hidden leftovers
    }

    @Test func moveAndUndoRestoreOriginalLocations() throws {
        let s = try Sandbox()
        let a = try s.file("src/a.txt")
        let report = s.engine.run(.move, [a], to: try s.folder("dst"))
        #expect(s.exists("dst/a.txt") && !s.exists("src/a.txt"))
        let undone = s.engine.undo(try #require(report.undo))
        #expect(undone.failed.isEmpty)
        #expect(s.exists("src/a.txt") && !s.exists("dst/a.txt"))
    }

    @Test func trashAndUndoPutBack() throws {
        let s = try Sandbox()
        let a = try s.file("docs/a.txt")
        let report = s.engine.run(.trash, [a], to: nil)
        #expect(!s.exists("docs/a.txt"))
        _ = s.engine.undo(try #require(report.undo))
        #expect(s.exists("docs/a.txt"))
    }

    @Test func undoOfCopyTrashesTheCopies() throws {
        let s = try Sandbox()
        let a = try s.file("src/a.txt")
        let report = s.engine.run(.copy, [a], to: try s.folder("dst"))
        _ = s.engine.undo(try #require(report.undo))
        #expect(!s.exists("dst/a.txt"))
        #expect(s.exists("src/a.txt"))
        #expect(s.names("Trash") == ["a.txt"])  // copies go to the Trash, never deleted outright
    }

    @Test func undoNeverOverwritesSomethingNewAtTheOriginalPath() throws {
        let s = try Sandbox()
        let a = try s.file("src/a.txt", "moved")
        let report = s.engine.run(.move, [a], to: try s.folder("dst"))
        try s.file("src/a.txt", "newcomer")
        let undone = s.engine.undo(try #require(report.undo))
        #expect(undone.failed.count == 1)
        #expect(s.read("src/a.txt") == "newcomer")
        #expect(s.read("dst/a.txt") == "moved")
    }

    @Test func cancellationStopsBeforeTheNextItem() throws {
        let s = try Sandbox()
        let files = try (0..<5).map { try s.file("src/f\($0).txt") }
        let token = CancellationToken()
        let report = s.engine.run(.copy, files, to: try s.folder("dst"), cancel: token) { done, _, _ in
            if done == 2 { token.cancel() }
        }
        #expect(report.done.count == 2)
        #expect(report.results.filter { $0.outcome == .cancelled }.count == 3)
        #expect(s.names("dst").count == 2)
    }

    @Test func preflightCatchesProblemsBeforeAnythingHappens() throws {
        let s = try Sandbox()
        let a = try s.file("src/a.txt")
        let folder = try s.folder("src/inner")
        let readOnly = try s.folder("ro")
        chmod(readOnly.path, 0o555)
        #expect(s.engine.preflight(.copy, [a], to: readOnly) == .destinationNotWritable)
        #expect(s.engine.preflight(.copy, [a], to: s.root.appendingPathComponent("missing")) == .destinationMissing)
        #expect(s.engine.preflight(.move, [s.root.appendingPathComponent("src")], to: folder) == .destinationInsideSource)
        #expect(s.engine.preflight(.trash, [s.root.appendingPathComponent("gone.txt")], to: nil) == .sourcesMissing(1))
        #expect(s.engine.preflight(.copy, [a], to: s.root.appendingPathComponent("dst-ok"), available: { _ in 0 })
            == .destinationMissing)
        let dst = try s.folder("dst")
        // Needed space counts allocated blocks, so even a 1-byte file needs a block.
        guard case .insufficientSpace(let needed, 0)? = s.engine.preflight(.copy, [a], to: dst, available: { _ in 0 }) else {
            Issue.record("expected insufficient space")
            return
        }
        #expect(needed > 0)
        #expect(s.engine.preflight(.copy, [a], to: dst) == nil)
    }

    @Test func duplicateAndRename() throws {
        let s = try Sandbox()
        let a = try s.file("docs/plan.md")
        _ = s.engine.run(.duplicate, [a], to: nil)
        #expect(s.names("docs") == ["plan copy.md", "plan.md"])
        let renamed = s.engine.rename(a, to: "final.md")
        #expect(renamed.done.count == 1)
        #expect(s.exists("docs/final.md"))
        _ = s.engine.undo(try #require(renamed.undo))
        #expect(s.exists("docs/plan.md") && !s.exists("docs/final.md"))
        #expect(s.engine.rename(a, to: "plan copy.md").failed.count == 1)  // never overwrite on rename
    }
}
