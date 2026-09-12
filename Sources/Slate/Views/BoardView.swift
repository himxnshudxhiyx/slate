import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BoardView: View {
    @Environment(\.modelContext) private var context
    @Query private var tasks: [TaskItem]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(TaskStatus.boardOrder) { status in
                    BoardColumn(status: status, tasks: column(status))
                }
            }
            .padding(Theme.gutter)
        }
        .navigationTitle("Board")
    }

    private func column(_ status: TaskStatus) -> [TaskItem] {
        let items = tasks.filter { $0.status == status }
        if status == .done {
            return items.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
                .prefix(25).map { $0 }
        }
        return items.sorted { $0.sortIndex < $1.sortIndex }
    }
}

struct BoardColumn: View {
    let status: TaskStatus
    let tasks: [TaskItem]

    @Environment(\.modelContext) private var context
    @State private var isTargeted = false
    @State private var newTitle = ""
    @FocusState private var addFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: status.symbol).foregroundStyle(status.tint)
                Text(status.title).font(.app(12, .semibold))
                Text("\(tasks.count)")
                    .font(.app(10, .medium))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                Spacer()
                if status != .done {
                    Button { addFocused = true } label: {
                        Image(systemName: "plus").font(.app(10, .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)

            if status != .done {
                TextField("Add task", text: $newTitle)
                    .textFieldStyle(.plain)
                    .font(.app(12))
                    .focused($addFocused)
                    .padding(.horizontal, Theme.rowInset).padding(.vertical, 6)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                    .onSubmit(add)
            }

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(tasks) { task in
                        BoardCard(task: task)
                            .draggable(TaskTransfer(id: task.persistentModelID.hashValue, title: task.title)) {
                                Text(task.title).padding(6)
                            }
                            .dropDestination(for: TaskTransfer.self) { items, _ in
                                drop(items, before: task)
                            }
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.never)
        }
        .frame(width: Theme.columnWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(isTargeted ? status.tint.opacity(0.12) : Color.primary.opacity(0.04))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isTargeted ? status.tint.opacity(0.6) : .clear, lineWidth: 1.5)
        }
        .dropDestination(for: TaskTransfer.self) { items, _ in
            drop(items, before: nil)
        } isTargeted: { isTargeted = $0 }
    }

    private func add() {
        var draft = QuickParse.parse(newTitle)
        guard !draft.isEmpty else { return }
        if !draft.statusWasExplicit { draft.status = status }
        TaskEngine.create(draft, in: context)
        newTitle = ""
    }

    private func drop(_ items: [TaskTransfer], before neighbour: TaskItem?) -> Bool {
        guard let transfer = items.first,
              let task = TaskTransfer.resolve(transfer, in: context) else { return false }
        guard task !== neighbour else { return false }
        withAnimation(.snappy) {
            TaskEngine.move(task, to: status, in: context, before: neighbour)
        }
        return true
    }
}

struct BoardCard: View {
    let task: TaskItem
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 7) {
                CompleteButton(task: task)
                Text(task.title)
                    .font(.app(12.5))
                    .strikethrough(task.isDone, color: .secondary)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            MetaRow(task: task)
                .padding(.leading, 21)
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .fill(Color(nsColor: .controlBackgroundColor))
                .shadow(color: .black.opacity(hovering ? 0.12 : 0.06), radius: hovering ? 4 : 2, y: 1)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .strokeBorder(app.selection === task ? Color.accentColor : .clear, lineWidth: 1.5)
        }
        .onHover { hovering = $0 }
        .contentShape(Rectangle())
        .onTapGesture { app.select(task) }
        .contextMenu { TaskContextMenu(task: task) }
    }
}

/// Drag payload — SwiftData identifiers aren't Codable, so carry a hash and re-resolve on drop.
struct TaskTransfer: Codable, Transferable {
    var id: Int
    var title: String

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .slateTask)
    }

    @MainActor
    static func resolve(_ transfer: TaskTransfer, in context: ModelContext) -> TaskItem? {
        let all = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        return all.first { $0.persistentModelID.hashValue == transfer.id }
    }
}

extension UTType {
    static let slateTask = UTType(exportedAs: "com.himanshu.slate.task")
}
