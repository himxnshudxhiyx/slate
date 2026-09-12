import Foundation
import SwiftData

@Model
final class TaskItem {
    var title: String = ""
    var notes: String = ""
    var statusRaw: String = TaskStatus.backlog.rawValue
    var priorityRaw: Int = Priority.none.rawValue
    var tags: [String] = []
    var dueDate: Date?
    var estimateMinutes: Int = 0
    var blockedReason: String = ""
    var sortIndex: Double = 0

    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var completedAt: Date?

    /// Optional so existing tasks migrate without needing a value.
    var assignee: Person?
    var sprint: Sprint?

    @Relationship(deleteRule: .cascade, inverse: \Subtask.parent)
    var subtasks: [Subtask] = []

    init(title: String,
         status: TaskStatus = .backlog,
         priority: Priority = .none,
         tags: [String] = [],
         dueDate: Date? = nil,
         estimateMinutes: Int = 0,
         notes: String = "",
         sortIndex: Double = 0) {
        self.title = title
        self.statusRaw = status.rawValue
        self.priorityRaw = priority.rawValue
        self.tags = tags
        self.dueDate = dueDate
        self.estimateMinutes = estimateMinutes
        self.notes = notes
        self.sortIndex = sortIndex
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

extension TaskItem {
    var status: TaskStatus {
        get { TaskStatus(rawValue: statusRaw) ?? .backlog }
        set { statusRaw = newValue.rawValue }
    }

    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .none }
        set { priorityRaw = newValue.rawValue }
    }

    var isDone: Bool { status == .done }

    var openSubtaskCount: Int { subtasks.filter { !$0.isDone }.count }

    var isOverdue: Bool {
        guard let dueDate, !isDone else { return false }
        return dueDate < Calendar.current.startOfDay(for: Date())
    }

    var isDueToday: Bool {
        guard let dueDate, !isDone else { return false }
        return Calendar.current.isDateInToday(dueDate)
    }

}

@Model
final class Subtask {
    var title: String = ""
    var isDone: Bool = false
    var order: Int = 0
    var parent: TaskItem?

    init(title: String, order: Int = 0) {
        self.title = title
        self.order = order
    }
}

