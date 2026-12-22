import AppKit
import SwiftUI

@main
struct BetterFinderApp: App {
    static let mainWindowAutosaveName = "BetterFinderMainWindow"
    // The model lives on the delegate rather than in `@State`: SwiftUI's macro plugin ships
    // only with full Xcode, and this project builds with the Command Line Tools alone.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private var model: AppModel { delegate.model }

    init() {
        Diagnostics.runIfRequested()
    }

    var body: some Scene {
        Window("BetterFinder", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 860, minHeight: 480)
                .background(WindowFrameAutosave(name: Self.mainWindowAutosaveName))
        }
        .commands { AppCommands(model: model) }

        Window("Recents Diagnostics", id: "diagnostics") {
            DiagnosticsView()
                .environment(model)
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (`swift run`) rather than from the .app bundle.
        model.applyHotKey(HotKeyPreset.saved)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // After sleep or when drives come and go, events may have been missed: re-sync.
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.didMountNotification,
                     NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.model.refreshVolumes()
                    self?.model.reload(preservingRows: true)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.saveCacheNow()
    }

    func applicationDidResignActive(_ notification: Notification) {
        model.setLiveUpdatesPaused(true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.setLiveUpdatesPaused(false)
        // Notice access granted or revoked in System Settings while we were in the background.
        model.refreshAccess()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
