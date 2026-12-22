import Darwin
import Foundation

/// Version, build number and commit embedded by scripts/build-app.sh.
enum BuildInfo {
    /// The full version, including any prerelease suffix (1.0.0-beta.1).
    static var version: String { value("BFVersion") ?? value("CFBundleShortVersionString") ?? "dev" }
    static var build: String { value("CFBundleVersion") ?? "0" }
    static var commit: String { value("BFCommit") ?? "unknown" }
    static var summary: String { "BetterFinder \(version) (\(build), \(commit))" }

    /// When this process started, from the kernel (so it includes time before main()).
    static let launchedAt: Date = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return Date() }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
    }()

    private static func value(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}
