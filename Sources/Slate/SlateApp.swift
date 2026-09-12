import SwiftUI
import SwiftData

@main
struct SlateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("Slate", id: "main") {
            RootView()
                .frame(minWidth: 800, minHeight: 520)
                .themed()
        }
        .modelContainer(DataController.container)
        .defaultSize(width: 1120, height: 720)
        .commands { SlateCommands() }

        MenuBarExtra {
            MenuBarView()
                .modelContainer(DataController.container)
                .frame(width: 340)
                .themed()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .modelContainer(DataController.container)
                .themed()
        }
    }
}

struct SlateCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Quick Capture") { QuickCaptureController.shared.show() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandMenu("Go") {
            Button("Today")     { AppState.shared.section = .today }.keyboardShortcut("1", modifiers: .command)
            Button("Board")     { AppState.shared.section = .board }.keyboardShortcut("2", modifiers: .command)
            Button("Calendar")  { AppState.shared.section = .calendar }.keyboardShortcut("3", modifiers: .command)
            Button("All Tasks") { AppState.shared.section = .all }.keyboardShortcut("4", modifiers: .command)
            Button("Sprints")   { AppState.shared.section = .sprints }.keyboardShortcut("5", modifiers: .command)
            Button("Team")      { AppState.shared.section = .team }.keyboardShortcut("6", modifiers: .command)
            Button("Archive")   { AppState.shared.section = .done }.keyboardShortcut("7", modifiers: .command)
            Button("Standup")   { AppState.shared.section = .standup }.keyboardShortcut("8", modifiers: .command)
            Button("Notes")     { AppState.shared.section = .notes }.keyboardShortcut("9", modifiers: .command)
            Button("Project")   { AppState.shared.section = .project }.keyboardShortcut("0", modifiers: .command)
            Divider()
            Button("Edit Task…") {
                if AppState.shared.selection != nil { AppState.shared.showEditor = true }
            }
            .keyboardShortcut("i", modifiers: .command)
            .disabled(AppState.shared.selection == nil)
        }
        CommandGroup(after: .toolbar) {
            AppearanceCommands()
        }
        CommandGroup(replacing: .help) {
            Link("Slate Shortcuts", destination: URL(string: "https://example.com")!)
                .hidden()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        HotKeyManager.shared.register {
            QuickCaptureController.shared.toggle()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyManager.shared.unregister()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NSApp.windows.first(where: \.canBecomeMain)?.makeKeyAndOrderFront(nil) }
        return true
    }
}
