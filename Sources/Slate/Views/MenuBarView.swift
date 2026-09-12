import SwiftUI
import SwiftData
import AppKit

struct MenuBarLabel: View {
    var body: some View {
        Image(systemName: "checklist")
    }
}

struct MenuBarView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openWindow) private var openWindow
    @Query private var tasks: [TaskItem]
    @State private var newTitle = ""

    private var todayList: [TaskItem] {
        tasks.filter { ($0.status == .today || $0.status == .inProgress) }
            .sorted { lhs, rhs in
                if lhs.status != rhs.status { return lhs.status == .inProgress }
                return lhs.priority.rawValue > rhs.priority.rawValue
            }
    }
    private var doneToday: Int {
        tasks.filter { $0.completedAt.map { Calendar.current.isDateInToday($0) } ?? false }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            quickAdd
            Divider()

            if todayList.isEmpty {
                Text("Nothing planned for today.")
                    .font(.app(12))
                    .foregroundStyle(.secondary)
                    .padding(Theme.gutter - 4)
            } else {
                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(todayList.prefix(9)) { task in
                            MenuTaskRow(task: task)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 260)
            }

            Divider()
            footer
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Today").font(.app(13, .semibold))
                Text("\(doneToday) done today")
                    .font(.app(10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(todayList.count)")
                .font(.app(12, .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Theme.gutter - 4)
        .padding(.vertical, 9)
    }

    private var quickAdd: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus.circle.fill").foregroundStyle(.secondary).font(.app(11))
            TextField("Add to today…", text: $newTitle)
                .textFieldStyle(.plain)
                .font(.app(12))
                .onSubmit {
                    var draft = QuickParse.parse(newTitle)
                    guard !draft.isEmpty else { return }
                    if !draft.statusWasExplicit { draft.status = .today }
                    TaskEngine.create(draft, in: context)
                    newTitle = ""
                }
        }
        .padding(.horizontal, Theme.gutter - 4)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "main")
            } label: {
                Label("Open Slate", systemImage: "macwindow")
                    .font(.app(11.5))
            }
            .buttonStyle(.plain)

            Button {
                QuickCaptureController.shared.show()
            } label: {
                Label("Capture", systemImage: "bolt")
                    .font(.app(11.5))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                NSApp.terminate(nil)
            } label: {
                Text("Quit").font(.app(11.5))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Theme.gutter - 4)
        .padding(.vertical, 8)
    }
}

private struct MenuTaskRow: View {
    let task: TaskItem
    @Environment(\.modelContext) private var context
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            CompleteButton(task: task)
            Text(task.title)
                .font(.app(12))
                .lineLimit(1)
            Spacer(minLength: 4)
            if task.priority.rawValue >= Priority.high.rawValue {
                Text(task.priority.short)
                    .font(.app(9.5, .medium))
                    .foregroundStyle(task.priority.tint)
            }
        }
        .padding(.horizontal, Theme.gutter - 4)
        .padding(.vertical, 5)
        .background(hovering ? Color.primary.opacity(0.06) : .clear)
        .onHover { hovering = $0 }
    }
}
