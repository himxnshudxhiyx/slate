import Foundation
import SwiftData

/// All mutations go through here so timer bookkeeping and ordering stay consistent.
@MainActor
enum TaskEngine {

    // MARK: - Creation

    @discardableResult
    static func create(_ draft: TaskDraft, in context: ModelContext) -> TaskItem {
        let task = TaskItem(title: draft.title,
                            status: draft.status,
                            priority: draft.priority,
                            tags: draft.tags,
                            dueDate: draft.dueDate,
                            estimateMinutes: draft.estimateMinutes,
                            notes: draft.notes,
                            sortIndex: nextSortIndex(for: draft.status, in: context))
        if let name = draft.assigneeName { task.assignee = person(named: name, in: context) }
        if let name = draft.sprintName { task.sprint = sprint(named: name, in: context) }
        context.insert(task)
        save(context)
        return task
    }

    // MARK: - Team & sprints

    /// Matches an existing teammate case-insensitively, and creates one if the
    /// name is new — typing `+priya` shouldn't fail silently because the person
    /// hasn't been added to the Team page yet.
    @discardableResult
    static func person(named name: String, in context: ModelContext) -> Person? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        let existing = (try? context.fetch(FetchDescriptor<Person>())) ?? []
        if let match = existing.first(where: { $0.name.lowercased() == trimmed.lowercased() }) {
            return match
        }
        let created = Person(name: trimmed.capitalized)
        context.insert(created)
        return created
    }

    @discardableResult
    static func sprint(named name: String, in context: ModelContext) -> Sprint? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        let existing = (try? context.fetch(FetchDescriptor<Sprint>())) ?? []
        if let match = existing.first(where: { $0.name.lowercased() == trimmed.lowercased() }) {
            return match
        }
        // Capitalise only the first letter, unlike a person's name: `.capitalized`
        // would turn "API cleanup" into "Api Cleanup".
        let display = trimmed.prefix(1).uppercased() + trimmed.dropFirst()
        let created = Sprint(name: display)
        context.insert(created)
        return created
    }

    /// The sprint covering today, else the next one starting.
    static func currentSprint(in context: ModelContext) -> Sprint? {
        let all = (try? context.fetch(FetchDescriptor<Sprint>())) ?? []
        if let active = all.first(where: \.isActive) { return active }
        return all.filter { !$0.isFinished }.min { $0.startDate < $1.startDate }
    }

    // MARK: - Status & ordering

    static func move(_ task: TaskItem, to status: TaskStatus, in context: ModelContext, before neighbour: TaskItem? = nil) {
        if status == .done {
            complete(task, in: context)
            return
        }
        if task.status == .done { task.completedAt = nil }

        task.status = status
        task.sortIndex = neighbour.map { insertIndex(before: $0, in: status, context: context) }
            ?? nextSortIndex(for: status, in: context)
        task.updatedAt = Date()
        save(context)
    }

    static func complete(_ task: TaskItem, in context: ModelContext) {
        task.status = .done
        task.completedAt = Date()
        task.updatedAt = Date()
        save(context)
    }

    static func reopen(_ task: TaskItem, in context: ModelContext) {
        task.status = .today
        task.completedAt = nil
        task.updatedAt = Date()
        task.sortIndex = nextSortIndex(for: .today, in: context)
        save(context)
    }

    static func toggleDone(_ task: TaskItem, in context: ModelContext) {
        task.isDone ? reopen(task, in: context) : complete(task, in: context)
    }

    static func delete(_ task: TaskItem, in context: ModelContext) {
        context.delete(task)
        save(context)
    }

    // MARK: - Subtasks

    static func addSubtask(_ title: String, to task: TaskItem, in context: ModelContext) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let sub = Subtask(title: trimmed, order: (task.subtasks.map(\.order).max() ?? -1) + 1)
        sub.parent = task
        context.insert(sub)
        task.updatedAt = Date()
        save(context)
    }

    // MARK: - Helpers

    static func nextSortIndex(for status: TaskStatus, in context: ModelContext) -> Double {
        let raw = status.rawValue
        var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.statusRaw == raw })
        descriptor.sortBy = [SortDescriptor(\.sortIndex, order: .reverse)]
        descriptor.fetchLimit = 1
        let highest = (try? context.fetch(descriptor))?.first?.sortIndex ?? 0
        return highest + 1024
    }

    private static func insertIndex(before neighbour: TaskItem, in status: TaskStatus, context: ModelContext) -> Double {
        let raw = status.rawValue
        var descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.statusRaw == raw })
        descriptor.sortBy = [SortDescriptor(\.sortIndex)]
        let column = (try? context.fetch(descriptor)) ?? []
        guard let idx = column.firstIndex(where: { $0 === neighbour }) else {
            return nextSortIndex(for: status, in: context)
        }
        let above = idx > 0 ? column[idx - 1].sortIndex : neighbour.sortIndex - 2048
        return (above + neighbour.sortIndex) / 2
    }

    static func save(_ context: ModelContext) {
        do { try context.save() } catch { NSLog("Slate save failed: \(error)") }
    }
}
