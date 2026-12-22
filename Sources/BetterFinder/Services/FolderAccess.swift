import AppKit
import Foundation
import Security

/// Whether BetterFinder may read a folder. macOS guards Desktop, Documents and Downloads
/// (and removable or network volumes) per app; reading one for the first time shows the
/// system consent prompt.
enum AccessState: String, Sendable {
    /// Not checked yet: checking may show the macOS prompt, so we wait for the user to opt in.
    case unknown
    case granted
    case denied
    case missing

    var title: String {
        switch self {
        case .unknown: "Not requested"
        case .granted: "Allowed"
        case .denied: "Not allowed"
        case .missing: "Not found"
        }
    }

    var symbol: String {
        switch self {
        case .unknown: "questionmark.circle"
        case .granted: "checkmark.circle.fill"
        case .denied: "lock.fill"
        case .missing: "minus.circle"
        }
    }
}

enum FolderAccess {
    /// Reads the folder's listing. May show the macOS consent prompt; call off the main thread.
    static func check(_ url: URL) -> AccessState {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .missing
        }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: url.path)
            return .granted
        } catch {
            return .denied
        }
    }

    /// True when this app's files were replaced after it launched, as a rebuild does. macOS then
    /// refuses the running copy's folder access without asking, even if System Settings shows it
    /// as allowed; only a relaunch fixes it.
    static func replacedSinceLaunch() -> Bool {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
        return SecCodeCheckValidity(code, [], nil) != errSecSuccess
    }

    /// True when a shell started this process (e.g. running the executable in Terminal). macOS then
    /// applies the terminal's folder permissions, not BetterFinder's, so access can be denied even
    /// though BetterFinder is allowed. Apps opened from Finder, the Dock or `open` are children of launchd.
    static let startedFromShell = getppid() != 1

    /// Starts a fresh copy of the app from disk and quits this one.
    @MainActor static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain && e.code == NSFileReadNoPermissionError { return true }
        if e.domain == NSPOSIXErrorDomain && (e.code == Int(EPERM) || e.code == Int(EACCES)) { return true }
        if let underlying = e.userInfo[NSUnderlyingErrorKey] as? Error { return isPermissionError(underlying) }
        return false
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
            NSWorkspace.shared.open(url)
        }
    }
}
