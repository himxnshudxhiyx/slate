import SwiftUI
import SwiftData

struct TaskListView: View {
    let title: String
    let tasks: [TaskItem]
    var showStatus = true

    var body: some View {
        Group {
            if tasks.isEmpty {
                ContentUnavailableView("Nothing here", systemImage: "checkmark.circle",
                                       description: Text("No tasks match this view."))
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(tasks) { task in
                            TaskRowView(task: task, showStatus: showStatus)
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.vertical, Theme.gutter - 2)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle(title)
    }
}
