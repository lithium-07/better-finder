import AppKit
import SwiftUI

@main
struct BetterFinderApp: App {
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
        }
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private let shortcut = GlobalShortcut()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (`swift run`) rather than from the .app bundle.
        if !shortcut.register() { model.hotkeyError = "Shortcut unavailable (⌃⌥⌘F)" }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
