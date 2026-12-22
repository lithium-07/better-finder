import Foundation

/// Version, build number and commit embedded by scripts/build-app.sh.
enum BuildInfo {
    static var version: String { value("CFBundleShortVersionString") ?? "dev" }
    static var build: String { value("CFBundleVersion") ?? "0" }
    static var commit: String { value("BFCommit") ?? "unknown" }
    static var summary: String { "BetterFinder \(version) (\(build), \(commit))" }

    private static func value(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}
