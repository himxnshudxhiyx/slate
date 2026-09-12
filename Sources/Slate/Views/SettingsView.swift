import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var tasks: [TaskItem]
    @AppStorage("hotkeyEnabled") private var hotkeyEnabled = true
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @State private var transferMessage: String?

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gear") }
            openProject.tabItem { Label("OpenProject", systemImage: "point.3.connected.trianglepath.dotted") }
            data.tabItem { Label("Data", systemImage: "internaldrive") }
        }
        .frame(width: 520, height: 420)
    }

    private var general: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppAppearance.allCases) { option in
                    Label(option.title, systemImage: option.symbol).tag(option)
                }
            }
            .pickerStyle(.segmented)

            Toggle("Global quick capture hot key", isOn: $hotkeyEnabled)
                .onChange(of: hotkeyEnabled) { _, on in
                    if on {
                        HotKeyManager.shared.register { QuickCaptureController.shared.toggle() }
                    } else {
                        HotKeyManager.shared.unregister()
                    }
                }
            LabeledContent("Shortcut", value: "⌃⌥Space")

            Section("Capture syntax") {
                Text(verbatim: """
                #tag        add a tag
                !p1 … !p4   priority (or !urgent, !high)
                >today      status: today / doing / blocked / backlog
                @tomorrow   due date (today, fri, +3, 2026-09-20)
                ~45m        estimate (~2h also works)
                """)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var openProject: some View {
        ConnectView()
    }

    private var data: some View {
        Form {
            LabeledContent("Tasks", value: "\(tasks.count)")
            LabeledContent("Completed", value: "\(tasks.filter(\.isDone).count)")

            Section("Backup") {
                Button("Export All Data…") { exportArchive() }
                Button("Import Data…") { importArchive() }
                if let message = transferMessage {
                    Text(message).font(.app(11)).foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Reveal Database in Finder") {
                    let url = FileManager.default
                        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("Slate", isDirectory: true)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                Button("Reveal Backups in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([DataController.backupsFolder])
                }
                Button("Export as Markdown…") { exportMarkdown() }
            }
        }
        .formStyle(.grouped)
    }

    /// JSON round-trips everything; the Markdown export below is for reading,
    /// not for restoring.
    private func exportArchive() {
        let panel = NSSavePanel()
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "slate-\(stamp.string(from: Date())).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Transfer.encode(Transfer.archive(from: context))
            try data.write(to: url)
            transferMessage = "Exported to \(url.lastPathComponent)"
        } catch {
            transferMessage = error.localizedDescription
        }
    }

    private func importArchive() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let archive = try Transfer.decode(try Data(contentsOf: url))
            let result = Transfer.merge(archive, into: context)
            transferMessage = result.summary
        } catch {
            transferMessage = error.localizedDescription
        }
    }

    private func exportMarkdown() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "slate-export.md"
        guard panel.runModal() == .OK, let url = panel.url else { return }

        var out = "# Slate export — \(Fmt.shortDay(Date()))\n"
        for status in TaskStatus.boardOrder {
            let group = tasks.filter { $0.status == status }
            guard !group.isEmpty else { continue }
            out += "\n## \(status.title)\n"
            for task in group.sorted(by: { $0.sortIndex < $1.sortIndex }) {
                out += "- [\(task.isDone ? "x" : " ")] \(task.title)"
                var meta: [String] = []
                if task.priority != .none { meta.append(task.priority.short) }
                if !task.tags.isEmpty { meta.append(task.tags.map { "#\($0)" }.joined(separator: " ")) }
                if !meta.isEmpty { out += "  _(\(meta.joined(separator: " · ")))_" }
                out += "\n"
                for sub in task.subtasks.sorted(by: { $0.order < $1.order }) {
                    out += "  - [\(sub.isDone ? "x" : " ")] \(sub.title)\n"
                }
            }
        }
        try? out.write(to: url, atomically: true, encoding: .utf8)
    }
}
