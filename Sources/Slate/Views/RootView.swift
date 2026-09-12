import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query private var allTasks: [TaskItem]
    private var app = AppState.shared

    private var tags: [String] {
        Array(Set(allTasks.flatMap(\.tags))).sorted()
    }

    var body: some View {
        @Bindable var app = app

        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 196, ideal: 214, max: 260)
        } detail: {
            detail
        }
        .sheet(isPresented: $app.showEditor) {
            if let task = app.selection {
                TaskEditorSheet(task: task) { app.closeEditor() }
            }
        }
        .environment(app)
        .searchable(text: $app.search, placement: .toolbar, prompt: "Search tasks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    QuickCaptureController.shared.show()
                } label: {
                    Label("New Task", systemImage: "plus")
                }
                .help("Quick capture (⌃⌥Space)")
            }
        }
        .onChange(of: app.selection) { _, newValue in
            if newValue != nil { app.showEditor = true }
        }
    }

    private var sidebar: some View {
        @Bindable var app = app

        return List(selection: $app.section) {
            Section {
                row(.today, badge: count { $0.status == .today || $0.status == .inProgress })
                row(.board, badge: nil)
                row(.calendar, badge: count { $0.dueDate != nil && !$0.isDone })
                row(.all, badge: count { !$0.isDone })
                row(.sprints, badge: nil)
                row(.team, badge: nil)
                row(.done, badge: nil)
                row(.standup, badge: nil)
                row(.notes, badge: nil)
            }

            Section("OpenProject") {
                row(.project, badge: nil)
            }

            if !tags.isEmpty {
                Section("Tags") {
                    ForEach(tags, id: \.self) { tag in
                        row(.tag(tag), badge: count { !$0.isDone && $0.tags.contains(tag) })
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func row(_ section: SidebarSection, badge: Int?) -> some View {
        Label(section.title, systemImage: section.symbol)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .badge(badge.flatMap { $0 > 0 ? $0 : nil } ?? 0)
            .tag(section)
    }

    private func count(_ predicate: (TaskItem) -> Bool) -> Int {
        allTasks.filter(predicate).count
    }

    @ViewBuilder
    private var detail: some View {
        if !app.search.isEmpty && app.section != .project && app.section != .notes {
            TaskListView(title: "Search", tasks: searchResults, showStatus: true)
        } else {
            switch app.section {
            case .today:   TodayView()
            case .board:   BoardView()
            case .calendar: CalendarView()
            case .sprints: SprintsView()
            case .team:    TeamView()
            case .all:     TaskListView(title: "All Tasks",
                                        tasks: sorted(allTasks.filter { !$0.isDone }),
                                        showStatus: true)
            case .done:    TaskListView(title: "Archive",
                                        tasks: allTasks.filter(\.isDone)
                                            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) },
                                        showStatus: false)
            case .standup: StandupView()
            case .notes:   NotesView()
            case .project: ProjectView()
            case .tag(let tag):
                TaskListView(title: "#\(tag)",
                             tasks: sorted(allTasks.filter { $0.tags.contains(tag) && !$0.isDone }),
                             showStatus: true)
            }
        }
    }

    private var searchResults: [TaskItem] {
        let needle = app.search.lowercased()
        return sorted(allTasks.filter {
            $0.title.lowercased().contains(needle)
            || $0.notes.lowercased().contains(needle)
            || $0.tags.contains { $0.contains(needle) }
        })
    }

    private func sorted(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { lhs, rhs in
            if lhs.status != rhs.status {
                return TaskStatus.boardOrder.firstIndex(of: lhs.status)! > TaskStatus.boardOrder.firstIndex(of: rhs.status)!
            }
            if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
            return lhs.sortIndex < rhs.sortIndex
        }
    }
}

