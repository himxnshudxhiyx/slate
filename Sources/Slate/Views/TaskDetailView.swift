import SwiftUI
import SwiftData

struct TaskDetailView: View {
    @Bindable var task: TaskItem
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \Sprint.startDate, order: .reverse) private var sprints: [Sprint]
    @State private var newSubtask = ""
    @State private var newTag = ""
    @State private var hasDueDate = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TextField("Task title", text: $task.title, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.app(16, .semibold))
                    .frame(minHeight: 24)
                    .onChange(of: task.title) { _, _ in touch() }

                controls
                Divider()
                subtaskSection
                Divider()
                tagSection
                Divider()
                notesSection

                if task.status == .blocked {
                    VStack(alignment: .leading, spacing: 5) {
                        label("Blocked because")
                        TextField("What's blocking this?", text: $task.blockedReason, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .font(.app(12))
                            .onChange(of: task.blockedReason) { _, _ in touch() }
                    }
                }

                footer
            }
            .padding(Theme.gutter)
        }
        .onAppear { hasDueDate = task.dueDate != nil }
        .onChange(of: task.persistentModelID) { _, _ in hasDueDate = task.dueDate != nil }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Status", selection: Binding(
                get: { task.status },
                set: { TaskEngine.move(task, to: $0, in: context) }
            )) {
                ForEach(TaskStatus.boardOrder) { status in
                    Label(status.title, systemImage: status.symbol).tag(status)
                }
            }

            Picker("Priority", selection: Binding(
                get: { task.priority },
                set: { task.priority = $0; touch() }
            )) {
                ForEach(Priority.allCases) { p in
                    Text(p.title).tag(p)
                }
            }

            Picker("Assignee", selection: Binding(
                get: { task.assignee?.persistentModelID },
                set: { id in
                    task.assignee = people.first { $0.persistentModelID == id }
                    touch()
                }
            )) {
                Text("Unassigned").tag(Optional<PersistentIdentifier>.none)
                ForEach(people) { person in
                    Text(person.name).tag(Optional(person.persistentModelID))
                }
            }

            Picker("Sprint", selection: Binding(
                get: { task.sprint?.persistentModelID },
                set: { id in
                    task.sprint = sprints.first { $0.persistentModelID == id }
                    touch()
                }
            )) {
                Text("No sprint").tag(Optional<PersistentIdentifier>.none)
                ForEach(sprints) { sprint in
                    Text(sprint.name).tag(Optional(sprint.persistentModelID))
                }
            }

            Toggle("Due date", isOn: $hasDueDate)
                .onChange(of: hasDueDate) { _, on in
                    task.dueDate = on ? (task.dueDate ?? Calendar.current.startOfDay(for: Date())) : nil
                    touch()
                }

            if hasDueDate {
                DatePicker("", selection: Binding(
                    get: { task.dueDate ?? Date() },
                    set: { task.dueDate = $0; touch() }
                ), displayedComponents: .date)
                .labelsHidden()
            }

            HStack {
                Text("Estimate").font(.app(12))
                Spacer()
                TextField("0", value: $task.estimateMinutes, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 56)
                    .onChange(of: task.estimateMinutes) { _, _ in touch() }
                Text("min").font(.app(11)).foregroundStyle(.secondary)
            }
        }
        .font(.app(12))
    }

    private var subtaskSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Subtasks")
            ForEach(task.subtasks.sorted { $0.order < $1.order }) { sub in
                HStack(spacing: 7) {
                    Button {
                        sub.isDone.toggle()
                        touch()
                    } label: {
                        Image(systemName: sub.isDone ? "checkmark.square.fill" : "square")
                            .foregroundStyle(sub.isDone ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.plain)

                    TextField("", text: Binding(get: { sub.title }, set: { sub.title = $0; touch() }))
                        .textFieldStyle(.plain)
                        .font(.app(12))
                        .strikethrough(sub.isDone, color: .secondary)
                        .foregroundStyle(sub.isDone ? .secondary : .primary)

                    Button {
                        context.delete(sub)
                        TaskEngine.save(context)
                    } label: {
                        Image(systemName: "xmark").font(.app(9)).foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 7) {
                Image(systemName: "plus").font(.app(10)).foregroundStyle(.secondary)
                TextField("Add subtask", text: $newSubtask)
                    .textFieldStyle(.plain)
                    .font(.app(12))
                    .onSubmit {
                        TaskEngine.addSubtask(newSubtask, to: task, in: context)
                        newSubtask = ""
                    }
            }
        }
    }

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Tags")
            if !task.tags.isEmpty {
                FlowLayout(spacing: 5) {
                    ForEach(task.tags, id: \.self) { tag in
                        HStack(spacing: 3) {
                            Text("#\(tag)")
                            Button {
                                task.tags.removeAll { $0 == tag }
                                touch()
                            } label: {
                                Image(systemName: "xmark").font(.app(7))
                            }
                            .buttonStyle(.plain)
                        }
                        .font(.app(10.5))
                        .foregroundStyle(.purple)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.purple.opacity(0.12), in: Capsule())
                    }
                }
            }
            TextField("Add tag", text: $newTag)
                .textFieldStyle(.plain)
                .font(.app(12))
                .onSubmit {
                    let tag = newTag.trimmingCharacters(in: .whitespaces)
                        .replacingOccurrences(of: "#", with: "").lowercased()
                    if !tag.isEmpty && !task.tags.contains(tag) { task.tags.append(tag) }
                    newTag = ""
                    touch()
                }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            label("Notes")
            TextEditor(text: $task.notes)
                .font(.app(12))
                .frame(minHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                .onChange(of: task.notes) { _, _ in touch() }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Created \(Fmt.shortDay(task.createdAt))")
                .font(.app(10))
                .foregroundStyle(.tertiary)
            Button("Delete Task", role: .destructive) {
                app.select(nil)
                TaskEngine.delete(task, in: context)
            }
            .font(.app(11))
        }
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.app(9.5, .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.5)
    }

    private func touch() {
        task.updatedAt = Date()
        TaskEngine.save(context)
    }
}

/// Minimal wrapping stack for tag chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 260
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
