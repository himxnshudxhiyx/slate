import SwiftUI
import SwiftData

/// Task editing as a focused dialog rather than a side panel.
///
/// A sheet keeps the task you're editing at the centre of attention and works
/// the same from every view — Today, Board, Calendar, Sprints, Team — instead of
/// pushing the content aside only in the main window.
struct TaskEditorSheet: View {
    @Bindable var task: TaskItem
    var onClose: () -> Void

    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            TaskDetailView(task: task)
        }
        .frame(width: 580, height: 660)
    }

    private var header: some View {
        HStack(spacing: 10) {
            CompleteButton(task: task)

            VStack(alignment: .leading, spacing: 1) {
                Text(task.isDone ? "Completed task" : "Edit task")
                    .font(.app(12, .semibold))
                Text(task.status.title)
                    .font(.app(10.5))
                    .foregroundStyle(task.status.tint)
            }

            Spacer()

            Button("Done", action: onClose)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 11)
    }
}
