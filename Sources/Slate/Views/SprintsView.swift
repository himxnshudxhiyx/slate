import SwiftUI
import SwiftData

/// Sprint planning: what's in the current cycle, how far through it is, and
/// what's still sitting in the backlog waiting to be pulled in.
struct SprintsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(sort: \Sprint.startDate, order: .reverse) private var sprints: [Sprint]
    @Query private var tasks: [TaskItem]

    @State private var selected: Sprint?
    @State private var newName = ""
    @State private var naming = false
    @FocusState private var nameFocused: Bool

    private var current: Sprint? { selected ?? sprints.first(where: \.isActive) ?? sprints.first }

    private var backlog: [TaskItem] {
        tasks.filter { $0.sprint == nil && !$0.isDone }
            .sorted { $0.priority.rawValue > $1.priority.rawValue }
    }

    var body: some View {
        Group {
            if sprints.isEmpty { empty } else { content }
        }
        .navigationTitle("Sprints")
    }

    private var empty: some View {
        VStack(spacing: 18) {
            Image(systemName: "flag.checkered").font(.app(32)).foregroundStyle(.tint)
            VStack(spacing: 6) {
                Text("No sprints yet").font(.app(19, .semibold))
                Text("Group work into a cycle so you can see what this fortnight holds.")
                    .font(.app(12.5)).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                TextField("Sprint name", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .onSubmit(create)
                Button("Create", action: create)
                    .buttonStyle(.borderedProminent)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var content: some View {
        HSplitView {
            sprintList.frame(minWidth: Theme.listPaneMin, idealWidth: 250, maxWidth: 340)
            detail.frame(minWidth: Theme.detailPaneMin)
        }
    }

    private var sprintList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Sprints").font(.app(12, .semibold))
                Spacer()
                Button {
                    withAnimation(.snappy(duration: 0.15)) { naming = true }
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("New sprint")
            }
            .padding(.horizontal, Theme.gutter).padding(.vertical, 10)

            if naming {
                TextField("Sprint name", text: $newName)
                    .textFieldStyle(.plain)
                    .font(.app(11.5))
                    .focused($nameFocused)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    .padding(.horizontal, Theme.rowInset + 2)
                    .padding(.bottom, 4)
                    .onSubmit(create)
                    .onExitCommand { naming = false; newName = "" }
                    .task { nameFocused = true }
            }

            Divider()

            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(sprints) { sprint in
                        SprintRow(sprint: sprint, isSelected: current?.id == sprint.id)
                            .onTapGesture { selected = sprint }
                    }
                }
                .padding(8)
            }
        }
        .background(.quaternary.opacity(0.22))
    }

    @ViewBuilder
    private var detail: some View {
        if let sprint = current {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SprintHeader(sprint: sprint,
                                 backlog: backlog,
                                 onAdd: { pull($0, into: sprint) },
                                 onDelete: { delete(sprint) })

                    if sprint.tasks.isEmpty {
                        emptySprint(sprint)
                    } else {
                        ForEach(TaskStatus.boardOrder) { status in
                            let group = sprint.tasks.filter { $0.status == status }
                            if !group.isEmpty {
                                section(status.title, symbol: status.symbol, tint: status.tint, tasks: group)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
            .padding(.vertical, Theme.gutter + 4)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            ContentUnavailableView("Pick a sprint", systemImage: "flag.checkered")
        }
    }

    private func emptySprint(_ sprint: Sprint) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "tray").font(.app(22)).foregroundStyle(.tertiary)
            Text("No tasks in this sprint")
                .font(.app(13, .medium))
            Text(backlog.isEmpty
                 ? "Every task already belongs to a sprint."
                 : "Add work from the backlog, or set the sprint on a task while editing it.")
                .font(.app(11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
    }

    private func pull(_ task: TaskItem, into sprint: Sprint) {
        withAnimation(.snappy) {
            task.sprint = sprint
            task.updatedAt = Date()
            TaskEngine.save(context)
        }
    }

    private func section(_ title: String, symbol: String, tint: Color, tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title).font(.app(12, .semibold))
                Text("\(tasks.count)").font(.app(11)).foregroundStyle(.secondary)
            }
            .padding(.bottom, 3)
            ForEach(tasks) { task in TaskRowView(task: task) }
        }
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        let sprint = Sprint(name: name.isEmpty ? "Sprint \(sprints.count + 1)" : name)
        context.insert(sprint)
        TaskEngine.save(context)
        selected = sprint
        newName = ""
        naming = false
    }

    private func delete(_ sprint: Sprint) {
        // Tasks survive and fall back to the backlog.
        if current?.id == sprint.id { selected = nil }
        context.delete(sprint)
        TaskEngine.save(context)
    }
}

private struct SprintRow: View {
    let sprint: Sprint
    let isSelected: Bool
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(sprint.name).font(.app(12, .medium)).lineLimit(1)
                Spacer()
                if sprint.isActive {
                    Text("ACTIVE")
                        .font(.app(7.5, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4).padding(.vertical, 1.5)
                        .background(Color.green, in: Capsule())
                } else if sprint.isFinished {
                    Text("DONE").font(.app(7.5, .bold)).foregroundStyle(.tertiary)
                }
            }
            HStack(spacing: 5) {
                Text(sprint.dateRange).font(.app(9.5)).foregroundStyle(.secondary)
                Spacer()
                Text(sprint.tasks.isEmpty ? "empty"
                                          : "\(sprint.doneTasks.count)/\(sprint.tasks.count)")
                    .font(.app(9.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            if !sprint.tasks.isEmpty {
                ProgressView(value: sprint.progress)
                    .tint(sprint.isActive ? .green : .secondary)
                    .scaleEffect(x: 1, y: 0.6, anchor: .center)
            }
        }
        .padding(.horizontal, Theme.rowInset).padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 7)
                .fill(isSelected ? Color.accentColor.opacity(0.16)
                                 : (hovering ? Color.primary.opacity(0.05) : .clear))
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

private struct SprintHeader: View {
    @Bindable var sprint: Sprint
    let backlog: [TaskItem]
    var onAdd: (TaskItem) -> Void
    var onDelete: () -> Void

    @Environment(\.modelContext) private var context
    @State private var addingTasks = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                TextField("Sprint name", text: $sprint.name)
                    .textFieldStyle(.plain)
                    .font(.app(20, .semibold))
                    .lineLimit(1)
                    // A plain TextField keeps the intrinsic height of a normal
                    // control, which crops the descenders off a large font.
                    // fixedSize doesn't help — the height has to be explicit,
                    // and generous: 1.6x the point size clears the descender.
                    .frame(height: 32)

                if sprint.isActive {
                    Text("ACTIVE")
                        .font(.app(8, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.green, in: Capsule())
                } else if sprint.isFinished {
                    Text("FINISHED")
                        .font(.app(8, .bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }

                Spacer()
            }

            TextField("Add a goal for this sprint", text: $sprint.goal)
                .textFieldStyle(.plain)
                .font(.app(12.5))
                .foregroundStyle(sprint.goal.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))

            HStack(spacing: 18) {
                DatePicker("", selection: $sprint.startDate, displayedComponents: .date)
                    .labelsHidden().controlSize(.small)
                Image(systemName: "arrow.right").font(.app(9)).foregroundStyle(.tertiary)
                DatePicker("", selection: $sprint.endDate, displayedComponents: .date)
                    .labelsHidden().controlSize(.small)

                Spacer()

                if sprint.isActive {
                    stat("\(sprint.daysRemaining)", sprint.daysRemaining == 1 ? "day left" : "days left")
                }
                stat("\(sprint.doneTasks.count)/\(sprint.tasks.count)", "done")
            }

            if !sprint.tasks.isEmpty {
                ProgressView(value: sprint.progress)
                    .tint(sprint.isActive ? .green : .secondary)
            }

            HStack(spacing: 8) {
                Button {
                    addingTasks = true
                } label: {
                    Label("Add tasks", systemImage: "plus")
                }
                .controlSize(.small)
                .disabled(backlog.isEmpty)
                .help(backlog.isEmpty ? "Every task is already in a sprint" : "Pull work in from the backlog")
                .popover(isPresented: $addingTasks, arrowEdge: .bottom) {
                    AddTasksPopover(backlog: backlog) { task in
                        onAdd(task)
                        if backlog.count <= 1 { addingTasks = false }
                    }
                }

                Spacer()

                Button(role: .destructive, action: onDelete) {
                    Label("Delete sprint", systemImage: "trash")
                }
                .controlSize(.small)
                .help("Its tasks return to the backlog")
            }
        }
        .padding(Theme.gutter)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .onChange(of: sprint.name) { _, _ in TaskEngine.save(context) }
        .onChange(of: sprint.goal) { _, _ in TaskEngine.save(context) }
        .onChange(of: sprint.startDate) { _, _ in TaskEngine.save(context) }
        .onChange(of: sprint.endDate) { _, _ in TaskEngine.save(context) }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(value).font(.app(13, .semibold))
            Text(label).font(.app(11)).foregroundStyle(.secondary)
        }
    }
}


/// Backlog lives here rather than permanently below the sprint: a list of work
/// that *isn't* in the sprint shouldn't be the biggest thing on a sprint page.
private struct AddTasksPopover: View {
    let backlog: [TaskItem]
    var onAdd: (TaskItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Not in any sprint")
                .font(.app(10.5, .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.gutter).padding(.top, 10).padding(.bottom, 6)

            Divider()

            ScrollView {
                VStack(spacing: 1) {
                    ForEach(backlog) { task in
                        BacklogRow(task: task) { onAdd(task) }
                    }
                }
                .padding(5)
            }
            .frame(maxHeight: 280)
        }
        .frame(width: 330)
    }
}

private struct BacklogRow: View {
    let task: TaskItem
    var onAdd: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle").foregroundStyle(.tint).font(.app(12))
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).font(.app(12)).lineLimit(1)
                MetaRow(task: task, showStatus: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.rowInset).padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.primary.opacity(0.07) : .clear)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: onAdd)
    }
}
