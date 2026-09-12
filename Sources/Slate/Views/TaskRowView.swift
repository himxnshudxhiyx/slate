import SwiftUI
import SwiftData

struct TaskRowView: View {
    let task: TaskItem
    var showStatus = false

    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @State private var hovering = false

    private var isSelected: Bool { app.selection === task }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CompleteButton(task: task)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.app(13))
                    .strikethrough(task.isDone, color: .secondary)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                    .lineLimit(2)

                MetaRow(task: task, showStatus: showStatus)
            }

            Spacer(minLength: 6)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, Theme.rowInset)
        .background {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .fill(isSelected ? Color.accentColor.opacity(0.16)
                                 : (hovering ? Color.primary.opacity(0.05) : Color.clear))
        }
        .overlay(alignment: .leading) {
            if task.priority == .urgent && !task.isDone {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.red)
                    .frame(width: 3)
                    .padding(.vertical, 6)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { app.select(task) }
        .contextMenu { TaskContextMenu(task: task) }
    }
}

struct MetaRow: View {
    let task: TaskItem
    var showStatus = false

    var body: some View {
        let chips = buildChips()
        if !chips.isEmpty {
            HStack(spacing: 6) {
                ForEach(chips.indices, id: \.self) { i in chips[i] }
            }
            .font(.app(10.5))
        }
    }

    @ViewBuilder
    private func chip(_ text: String, systemImage: String? = nil, tint: Color = .secondary) -> some View {
        HStack(spacing: 3) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 5)
        .padding(.vertical, 1.5)
        .background(tint.opacity(0.12), in: Capsule())
    }

    private func buildChips() -> [AnyView] {
        var result: [AnyView] = []

        if let assignee = task.assignee {
            result.append(AnyView(
                HStack(spacing: 3) {
                    Avatar(person: assignee, size: 13)
                    Text(assignee.name)
                }
                .foregroundStyle(Palette.color(for: assignee.name))
                .padding(.horizontal, 4).padding(.vertical, 1.5)
                .background(Palette.color(for: assignee.name).opacity(0.13), in: Capsule())
            ))
        }
        if let sprint = task.sprint {
            result.append(AnyView(chip(sprint.name, systemImage: "flag.checkered",
                                       tint: sprint.isActive ? .green : .secondary)))
        }

        if showStatus && task.status != .done {
            result.append(AnyView(chip(task.status.title, systemImage: task.status.symbol, tint: task.status.tint)))
        }
        if task.priority != .none {
            result.append(AnyView(chip(task.priority.short, tint: task.priority.tint)))
        }
        if let due = task.dueDate {
            let tint: Color = task.isOverdue ? .red : (task.isDueToday ? .blue : .secondary)
            result.append(AnyView(chip(Fmt.due(due), systemImage: "calendar", tint: tint)))
        }
        if task.estimateMinutes > 0 {
            result.append(AnyView(chip(Fmt.estimate(task.estimateMinutes), systemImage: "target")))
        }
        if !task.subtasks.isEmpty {
            let done = task.subtasks.count - task.openSubtaskCount
            result.append(AnyView(chip("\(done)/\(task.subtasks.count)", systemImage: "checklist")))
        }
        for tag in task.tags.prefix(3) {
            result.append(AnyView(chip(tag, systemImage: "number", tint: Palette.color(for: tag))))
        }
        if !task.notes.isEmpty {
            result.append(AnyView(chip("", systemImage: "text.alignleft")))
        }
        return result
    }
}

struct CompleteButton: View {
    let task: TaskItem
    @Environment(\.modelContext) private var context

    var body: some View {
        Button {
            withAnimation(.snappy) { TaskEngine.toggleDone(task, in: context) }
        } label: {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .font(.app(14))
                .foregroundStyle(task.isDone ? Color.green : Color.secondary.opacity(0.7))
        }
        .buttonStyle(.plain)
        .help(task.isDone ? "Reopen" : "Complete")
    }
}

struct TaskContextMenu: View {
    let task: TaskItem
    @Environment(\.modelContext) private var context

    var body: some View {
        Menu("Move to") {
            ForEach(TaskStatus.boardOrder) { status in
                Button(status.title) { TaskEngine.move(task, to: status, in: context) }
                    .disabled(task.status == status)
            }
        }
        Menu("Priority") {
            ForEach(Priority.allCases.reversed()) { priority in
                Button(priority.title) {
                    task.priority = priority
                    task.updatedAt = Date()
                    TaskEngine.save(context)
                }
            }
        }
        Divider()
        Button("Delete", role: .destructive) { TaskEngine.delete(task, in: context) }
    }
}
