import Foundation
import Testing
@testable import BetterFinderCore

/// Run by scripts/operations-matrix.sh, which mounts small disk images and sets these variables.
/// Only an existing directory counts: an empty value must never fall back to the current folder.
private func volume(_ name: String) -> URL? {
    guard let path = ProcessInfo.processInfo.environment[name], !path.isEmpty else { return nil }
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
    return URL(fileURLWithPath: path, isDirectory: true)
}
private let secondVolume = volume("BF_SECOND_VOLUME")
private let readOnlyVolume = volume("BF_READONLY_VOLUME")

@Suite(.enabled(if: secondVolume != nil, "set by scripts/operations-matrix.sh"))
struct CrossVolumeTests {
    @Test func moveAcrossVolumesKeepsTheOriginalUntilTheCopyIsComplete() throws {
        let s = try Sandbox()
        let source = try s.file("src/report.txt", "contents")
        let target = secondVolume!.appendingPathComponent("move-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: target) }
        let report = s.engine.run(.move, [source], to: target)
        #expect(report.done.count == 1)
        #expect(!s.exists("src/report.txt"))
        #expect(try String(contentsOf: target.appendingPathComponent("report.txt"), encoding: .utf8) == "contents")
        _ = s.engine.undo(try #require(report.undo))
        #expect(s.read("src/report.txt") == "contents")
    }

    @Test func refusesACopyThatWouldNotFit() throws {
        let s = try Sandbox()
        let big = s.root.appendingPathComponent("big.bin")
        try Data(count: 64 * 1024 * 1024).write(to: big)  // larger than the 10 MB test volume
        #expect({ if case .insufficientSpace = s.engine.preflight(.copy, [big], to: secondVolume!) { true } else { false } }())
    }

    @Test func aCopyThatFailsMidwayLeavesNothingBehind() throws {
        let s = try Sandbox()
        let big = s.root.appendingPathComponent("big.bin")
        try Data(count: 64 * 1024 * 1024).write(to: big)
        let before = try FileManager.default.contentsOfDirectory(atPath: secondVolume!.path).filter { !$0.hasPrefix(".") || $0.contains("bf-partial") }
        // Skip preflight on purpose: the disk fills up during the copy.
        let report = s.engine.run(.copy, [big], to: secondVolume!)
        #expect(report.failed.count == 1)
        let after = try FileManager.default.contentsOfDirectory(atPath: secondVolume!.path).filter { !$0.hasPrefix(".") || $0.contains("bf-partial") }
        #expect(after == before)
    }
}

@Suite(.enabled(if: readOnlyVolume != nil, "set by scripts/operations-matrix.sh"))
struct ReadOnlyVolumeTests {
    @Test func refusesReadOnlyDestinations() throws {
        let s = try Sandbox()
        let file = try s.file("a.txt")
        #expect(s.engine.preflight(.copy, [file], to: readOnlyVolume!) == .destinationNotWritable)
        let report = s.engine.run(.copy, [file], to: readOnlyVolume!)
        #expect(report.failed.count == 1)
        #expect(s.exists("a.txt"))
    }
}
