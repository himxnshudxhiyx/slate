import Foundation
import SwiftData

/// A portable snapshot of everything Slate stores.
///
/// People and sprints are referenced by *name* rather than by identifier:
/// identifiers are meaningless outside the store they came from, and a name
/// survives a round trip into a fresh database.
struct SlateArchive: Codable {
    static let format = "slate.export"
    static let currentVersion = 1

    var format: String = SlateArchive.format
    var version: Int = SlateArchive.currentVersion
    var exportedAt: Date = Date()

    var people: [PersonRecord] = []
    var sprints: [SprintRecord] = []
    var tasks: [TaskRecord] = []
    var notes: [NoteRecord] = []

    struct PersonRecord: Codable {
        var name: String
        var role: String
        var createdAt: Date
    }

    struct SprintRecord: Codable {
        var name: String
        var goal: String
        var startDate: Date
        var endDate: Date
        var createdAt: Date
    }

    struct TaskRecord: Codable {
        var title: String
        var notes: String
        var status: String
        var priority: Int
        var tags: [String]
        var dueDate: Date?
        var estimateMinutes: Int
        var blockedReason: String
        var sortIndex: Double
        var createdAt: Date
        var updatedAt: Date
        var completedAt: Date?
        var assignee: String?
        var sprint: String?
        var subtasks: [SubtaskRecord]
    }

    struct SubtaskRecord: Codable {
        var title: String
        var isDone: Bool
        var order: Int
    }

    struct NoteRecord: Codable {
        var title: String
        var body: String
        var tags: [String]
        var isPinned: Bool
        var createdAt: Date
        var updatedAt: Date
    }

    var summary: String {
        "\(tasks.count) tasks · \(notes.count) notes · \(sprints.count) sprints · \(people.count) people"
    }
}

enum TransferError: LocalizedError {
    case notASlateArchive
    case futureVersion(Int)

    var errorDescription: String? {
        switch self {
        case .notASlateArchive:
            return "That file isn't a Slate export."
        case .futureVersion(let version):
            return "That export was made by a newer version of Slate (format \(version))."
        }
    }
}

@MainActor
enum Transfer {

    // MARK: - Export

    static func archive(from context: ModelContext) -> SlateArchive {
        var archive = SlateArchive()

        archive.people = ((try? context.fetch(FetchDescriptor<Person>())) ?? [])
            .map { .init(name: $0.name, role: $0.role, createdAt: $0.createdAt) }

        archive.sprints = ((try? context.fetch(FetchDescriptor<Sprint>())) ?? [])
            .map { .init(name: $0.name, goal: $0.goal, startDate: $0.startDate,
                         endDate: $0.endDate, createdAt: $0.createdAt) }

        archive.tasks = ((try? context.fetch(FetchDescriptor<TaskItem>())) ?? []).map { task in
            .init(title: task.title,
                  notes: task.notes,
                  status: task.statusRaw,
                  priority: task.priorityRaw,
                  tags: task.tags,
                  dueDate: task.dueDate,
                  estimateMinutes: task.estimateMinutes,
                  blockedReason: task.blockedReason,
                  sortIndex: task.sortIndex,
                  createdAt: task.createdAt,
                  updatedAt: task.updatedAt,
                  completedAt: task.completedAt,
                  assignee: task.assignee?.name,
                  sprint: task.sprint?.name,
                  subtasks: task.subtasks
                      .sorted { $0.order < $1.order }
                      .map { .init(title: $0.title, isDone: $0.isDone, order: $0.order) })
        }

        archive.notes = ((try? context.fetch(FetchDescriptor<Note>())) ?? [])
            .map { .init(title: $0.title, body: $0.body, tags: $0.tags,
                         isPinned: $0.isPinned, createdAt: $0.createdAt, updatedAt: $0.updatedAt) }

        return archive
    }

    static func encode(_ archive: SlateArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    // MARK: - Import

    static func decode(_ data: Data) throws -> SlateArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let archive = try? decoder.decode(SlateArchive.self, from: data),
              archive.format == SlateArchive.format else {
            throw TransferError.notASlateArchive
        }
        guard archive.version <= SlateArchive.currentVersion else {
            throw TransferError.futureVersion(archive.version)
        }
        return archive
    }

    struct ImportResult {
        var tasks = 0
        var notes = 0
        var sprints = 0
        var people = 0
        var skipped = 0

        var summary: String {
            var parts: [String] = []
            if tasks > 0 { parts.append("\(tasks) tasks") }
            if notes > 0 { parts.append("\(notes) notes") }
            if sprints > 0 { parts.append("\(sprints) sprints") }
            if people > 0 { parts.append("\(people) people") }
            if parts.isEmpty { return skipped > 0 ? "Nothing new — \(skipped) already present" : "Nothing to import" }
            var text = "Imported " + parts.joined(separator: ", ")
            if skipped > 0 { text += " · skipped \(skipped) already present" }
            return text
        }
    }

    /// Merges rather than replaces. An item already present — same title and
    /// creation instant — is skipped, so importing the same file twice doesn't
    /// duplicate your work.
    @discardableResult
    static func merge(_ archive: SlateArchive, into context: ModelContext) -> ImportResult {
        var result = ImportResult()

        var people = Dictionary(
            uniqueKeysWithValues: ((try? context.fetch(FetchDescriptor<Person>())) ?? [])
                .map { ($0.name.lowercased(), $0) })
        for record in archive.people where people[record.name.lowercased()] == nil {
            let person = Person(name: record.name, role: record.role)
            person.createdAt = record.createdAt
            context.insert(person)
            people[record.name.lowercased()] = person
            result.people += 1
        }

        var sprints = Dictionary(
            uniqueKeysWithValues: ((try? context.fetch(FetchDescriptor<Sprint>())) ?? [])
                .map { ($0.name.lowercased(), $0) })
        for record in archive.sprints where sprints[record.name.lowercased()] == nil {
            let sprint = Sprint(name: record.name)
            sprint.goal = record.goal
            sprint.startDate = record.startDate
            sprint.endDate = record.endDate
            sprint.createdAt = record.createdAt
            context.insert(sprint)
            sprints[record.name.lowercased()] = sprint
            result.sprints += 1
        }

        let existingTasks = Set(((try? context.fetch(FetchDescriptor<TaskItem>())) ?? [])
            .map { fingerprint($0.title, $0.createdAt) })
        for record in archive.tasks {
            guard !existingTasks.contains(fingerprint(record.title, record.createdAt)) else {
                result.skipped += 1
                continue
            }
            let task = TaskItem(title: record.title,
                                status: TaskStatus(rawValue: record.status) ?? .backlog,
                                priority: Priority(rawValue: record.priority) ?? .none,
                                tags: record.tags,
                                dueDate: record.dueDate,
                                estimateMinutes: record.estimateMinutes,
                                notes: record.notes,
                                sortIndex: record.sortIndex)
            task.blockedReason = record.blockedReason
            task.createdAt = record.createdAt
            task.updatedAt = record.updatedAt
            task.completedAt = record.completedAt
            task.assignee = record.assignee.flatMap { people[$0.lowercased()] }
            task.sprint = record.sprint.flatMap { sprints[$0.lowercased()] }
            context.insert(task)

            for sub in record.subtasks {
                let subtask = Subtask(title: sub.title, order: sub.order)
                subtask.isDone = sub.isDone
                subtask.parent = task
                context.insert(subtask)
            }
            result.tasks += 1
        }

        let existingNotes = Set(((try? context.fetch(FetchDescriptor<Note>())) ?? [])
            .map { fingerprint($0.title, $0.createdAt) })
        for record in archive.notes {
            guard !existingNotes.contains(fingerprint(record.title, record.createdAt)) else {
                result.skipped += 1
                continue
            }
            let note = Note(title: record.title, body: record.body)
            note.tags = record.tags
            note.isPinned = record.isPinned
            note.createdAt = record.createdAt
            note.updatedAt = record.updatedAt
            context.insert(note)
            result.notes += 1
        }

        try? context.save()
        return result
    }

    /// Title plus creation instant, rounded to the second — enough to recognise
    /// the same item without depending on store-local identifiers.
    static func fingerprint(_ title: String, _ createdAt: Date) -> String {
        "\(title.lowercased())|\(Int(createdAt.timeIntervalSince1970))"
    }
}
