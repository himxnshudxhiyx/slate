import Foundation
import SwiftData

@Model
final class Person {
    var name: String = ""
    var role: String = ""
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.assignee)
    var tasks: [TaskItem] = []

    init(name: String, role: String = "") {
        self.name = name
        self.role = role
        self.createdAt = Date()
    }

    /// "Priya Nair" → "PN", "shubham" → "SH"
    var initials: String {
        let parts = name.split(separator: " ").filter { !$0.isEmpty }
        if parts.count >= 2 {
            return parts.prefix(2).map { String($0.prefix(1)) }.joined().uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    var openTaskCount: Int { tasks.filter { !$0.isDone }.count }
}

@Model
final class Sprint {
    var name: String = ""
    var goal: String = ""
    var startDate: Date = Date()
    var endDate: Date = Date()
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.sprint)
    var tasks: [TaskItem] = []

    init(name: String, start: Date = Date(), length: Int = 14) {
        self.name = name
        self.startDate = Calendar.current.startOfDay(for: start)
        self.endDate = Calendar.current.date(byAdding: .day, value: length - 1, to: self.startDate) ?? start
        self.createdAt = Date()
    }

    var isActive: Bool {
        let today = Calendar.current.startOfDay(for: Date())
        return today >= Calendar.current.startOfDay(for: startDate)
            && today <= Calendar.current.startOfDay(for: endDate)
    }

    var isFinished: Bool {
        Calendar.current.startOfDay(for: Date()) > Calendar.current.startOfDay(for: endDate)
    }

    var openTasks: [TaskItem] { tasks.filter { !$0.isDone } }
    var doneTasks: [TaskItem] { tasks.filter(\.isDone) }

    /// 0–1. An empty sprint reads as 0 rather than "complete".
    var progress: Double {
        guard !tasks.isEmpty else { return 0 }
        return Double(doneTasks.count) / Double(tasks.count)
    }

    /// Days left including today; 0 once the end date has passed.
    var daysRemaining: Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let end = cal.startOfDay(for: endDate)
        guard end >= today else { return 0 }
        return (cal.dateComponents([.day], from: today, to: end).day ?? 0) + 1
    }

    var dateRange: String {
        "\(Fmt.due(startDate)) – \(Fmt.due(endDate))"
    }
}
