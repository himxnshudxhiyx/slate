import SwiftUI
import SwiftData

@main
struct SlateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("Slate", id: "main") {
            RootView()
                .frame(minWidth: 520, minHeight: 480)
                .themed()
        }
        .modelContainer(DataController.container)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands { SlateCommands() }
    }
}

struct SlateCommands: Commands {
    @AppStorage("layout") private var layout = PaneLayout.split

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Note") { SlateState.shared.newNote() }
                .keyboardShortcut("n")
        }
        CommandMenu("Format") {
            Button("Bold") { Format.bold.send() }.keyboardShortcut("b")
            Button("Italic") { Format.italic.send() }.keyboardShortcut("i")
            Button("Underline") { Format.underline.send() }.keyboardShortcut("u")
            Button("Strikethrough") { Format.strike.send() }.keyboardShortcut("x", modifiers: [.command, .shift])
            Divider()
            Menu("Text Colour") {
                Button("Default") { Format.color(nil).send() }
                ForEach(RichText.colors, id: \.key) { c in Button(c.name) { Format.color(c.key).send() } }
            }
            Button("Highlight") { Format.highlight("yellow").send() }.keyboardShortcut("h", modifiers: [.command, .shift])
            Menu("Highlight Colour") {
                ForEach(RichText.highlights, id: \.key) { h in Button(h.name) { Format.highlight(h.key).send() } }
                Button("No Highlight") { Format.highlight(nil).send() }
            }
            Divider()
            // Apple Notes' shortcuts.
            Button("Bulleted List") { Format.list(.bulleted).send() }.keyboardShortcut("7", modifiers: [.command, .shift])
            Button("Dashed List") { Format.list(.dashed).send() }.keyboardShortcut("8", modifiers: [.command, .shift])
            Button("Numbered List") { Format.list(.numbered).send() }.keyboardShortcut("9", modifiers: [.command, .shift])
            Button("Roman List") { Format.list(.roman).send() }
        }
        CommandGroup(after: .toolbar) {
            Picker("Layout", selection: $layout) {
                ForEach(PaneLayout.allCases) { Text($0.title).tag($0) }
            }
            AppearanceCommands()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NSApp.windows.first(where: \.canBecomeMain)?.makeKeyAndOrderFront(nil) }
        return true
    }

    /// Typing that hasn't paused yet still gets saved.
    @MainActor func applicationWillTerminate(_ notification: Notification) {
        BodyEditor.Coordinator.active?.save()
        try? DataController.context.save()
    }
}
