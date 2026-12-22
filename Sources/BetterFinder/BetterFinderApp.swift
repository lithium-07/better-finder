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

struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Tab") { model.newTab() }.keyboardShortcut("t")
            Button("Close Current Tab") { model.closeTab() }.keyboardShortcut("w", modifiers: [.command, .option])
                .disabled(model.tabs.count < 2)
            Button("Save Search") { model.saveSearch() }.keyboardShortcut("s").disabled(!model.isSearching)
            Button("Toggle Inspector") { model.inspectorVisible.toggle() }.keyboardShortcut("i")
            Button("Refresh") { model.reload() }.keyboardShortcut("r", modifiers: [.command, .shift])
            Button("New Folder") { model.newFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.currentFolder == nil)
            Divider()
            Button("Open") { model.openSelection() }
                .keyboardShortcut("o")
            Button("Quick Look") { model.toggleQuickLook() }
                .keyboardShortcut("y")
            Button("Show in Enclosing Folder") {
                if let url = model.selectedURLs.first { model.showInEnclosingFolder(url) }
            }
            .keyboardShortcut("r")
            Button("Reveal in Finder") { model.revealInFinder(model.selectedURLs) }
                .keyboardShortcut("r", modifiers: [.command, .option])
            Divider()
            Button("Rename…") { model.beginRename() }
            Button("Duplicate") { model.duplicate(model.selectedURLs) }
                .keyboardShortcut("d")
            Button("Copy Path") { model.copyPaths(model.selectedURLs) }
                .keyboardShortcut("c", modifiers: [.command, .option])
        }

        CommandMenu("Go") {
            Button("Back") { model.goBack() }
                .keyboardShortcut("[")
                .disabled(model.backStack.isEmpty)
            Button("Forward") { model.goForward() }
                .keyboardShortcut("]")
                .disabled(model.forwardStack.isEmpty)
            Button("Enclosing Folder") { model.goToEnclosingFolder() }
                .keyboardShortcut(.upArrow)
                .disabled(model.currentFolder == nil)
            Divider()
            Button("Recent Activity") { model.selection = .recents(.activity) }
                .keyboardShortcut("1")
            Button("Recently Opened") { model.selection = .recents(.opened) }
                .keyboardShortcut("2")
            Button("Recently Downloaded") { model.selection = .recents(.downloaded) }
                .keyboardShortcut("3")
            Divider()
            Button("Home") { model.selection = .folder(model.home) }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            Button("Desktop") { model.selection = .folder(model.home.appendingPathComponent("Desktop")) }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button("Documents") { model.selection = .folder(model.home.appendingPathComponent("Documents")) }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Downloads") { model.selection = .folder(model.home.appendingPathComponent("Downloads")) }
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
    }
}
