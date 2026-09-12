import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query private var tasks: [TaskItem]
    @State private var newTitle = ""

    private var inProgress: [TaskItem] {
        tasks.filter { $0.status == .inProgress }.sorted { $0.sortIndex < $1.sortIndex }
    }
    private var todayList: [TaskItem] {
        tasks.filter { $0.status == .today }.sorted { lhs, rhs in
            lhs.priority != rhs.priority ? lhs.priority.rawValue > rhs.priority.rawValue
                                         : lhs.sortIndex < rhs.sortIndex
        }
    }
    private var blocked: [TaskItem] {
        tasks.filter { $0.status == .blocked }.sorted { $0.sortIndex < $1.sortIndex }
    }
    private var completedToday: [TaskItem] {
        tasks.filter { task in
            guard let done = task.completedAt else { return false }
            return Calendar.current.isDateInToday(done)
        }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }
    private var suggestions: [TaskItem] {
        tasks.filter { $0.status == .backlog }
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
                let l = lhs.dueDate ?? .distantFuture, r = rhs.dueDate ?? .distantFuture
                return l < r
            }
            .prefix(4)
            .map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header

                inlineAdd

                if !inProgress.isEmpty {
                    group("In Progress", symbol: "bolt.fill", tint: .orange, tasks: inProgress)
                }

                group("Today", symbol: "sun.max", tint: .blue, tasks: todayList, emptyHint: "Nothing planned yet — pull something from the backlog below.")

                if !blocked.isEmpty {
                    group("Blocked", symbol: "exclamationmark.octagon", tint: .red, tasks: blocked)
                }

                if !completedToday.isEmpty {
                    group("Completed today", symbol: "checkmark.circle", tint: .green, tasks: completedToday)
                }

                if !suggestions.isEmpty {
                    backlogPicker
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, Theme.gutter + 4)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("Today")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Fmt.longDay(Date()))
                .font(.app(22, .semibold))
            HStack(spacing: 12) {
                stat("\(todayList.count + inProgress.count)", "planned")
                stat("\(completedToday.count)", "done")
            }
        }
        .padding(.horizontal, Theme.rowInset)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(value).font(.app(13, .semibold))
            Text(label).font(.app(12)).foregroundStyle(.secondary)
        }
    }

    private var inlineAdd: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill").foregroundStyle(.secondary)
            TextField("Add a task for today — try  Fix login bug #auth !p1 ~45m", text: $newTitle)
                .textFieldStyle(.plain)
                .font(.app(13))
                .onSubmit(add)
        }
        .padding(.horizontal, Theme.rowInset + 4)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
    }

    private func add() {
        var draft = QuickParse.parse(newTitle)
        guard !draft.isEmpty else { return }
        if !draft.statusWasExplicit { draft.status = .today }
        TaskEngine.create(draft, in: context)
        newTitle = ""
    }

    private func group(_ title: String, symbol: String, tint: Color, tasks: [TaskItem], emptyHint: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title).font(.app(12, .semibold))
                Text("\(tasks.count)").font(.app(11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.rowInset)
            .padding(.bottom, 4)

            if tasks.isEmpty, let emptyHint {
                Text(emptyHint)
                    .font(.app(12))
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, Theme.rowInset)
            } else {
                ForEach(tasks) { task in
                    TaskRowView(task: task)
                }
            }
        }
    }

    private var backlogPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pull from backlog")
                .font(.app(12, .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.rowInset)
            ForEach(suggestions) { task in
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.snappy) { TaskEngine.move(task, to: .today, in: context) }
                    } label: {
                        Image(systemName: "arrow.up.circle").foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                    .help("Move to Today")

                    VStack(alignment: .leading, spacing: 3) {
                        Text(task.title).font(.app(12.5)).lineLimit(1)
                        MetaRow(task: task)
                    }
                    Spacer()
                }
                .padding(.horizontal, Theme.rowInset)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .onTapGesture { app.select(task) }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
    }
}
