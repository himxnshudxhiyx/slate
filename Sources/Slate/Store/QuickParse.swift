import Foundation

struct TaskDraft {
    var title: String = ""
    var notes: String = ""
    var status: TaskStatus = .backlog
    var priority: Priority = .none
    var tags: [String] = []
    var dueDate: Date?
    var estimateMinutes: Int = 0
    var assigneeName: String?
    var sprintName: String?
    /// True when the text named a status explicitly, so views don't override it.
    var statusWasExplicit = false

    var isEmpty: Bool { title.trimmingCharacters(in: .whitespaces).isEmpty }
}

/// Turns a single typed line into a task.
///
///     Fix token refresh loop #auth !p1 >today @tomorrow ~90m +priya *sprint-12
///
/// `#tag`  tag        `!p1`–`!p4` / `!urgent`…  priority
/// `>col`  status     `@when` due date          `~30m` / `~2h` estimate
/// `+who`  assignee   `*name` sprint
enum QuickParse {
    static func parse(_ input: String) -> TaskDraft {
        var draft = TaskDraft()
        var words: [String] = []

        for token in input.split(separator: " ", omittingEmptySubsequences: true).map(String.init) {
            let body = String(token.dropFirst())
            switch token.first {
            case "#" where !body.isEmpty && !body.allSatisfy(\.isNumber):
                let tag = body.lowercased()
                if !draft.tags.contains(tag) { draft.tags.append(tag) }
            case "!" where !body.isEmpty:
                if let p = priority(from: body) { draft.priority = p } else { words.append(token) }
            case ">" where !body.isEmpty:
                if let s = status(from: body) {
                    draft.status = s
                    draft.statusWasExplicit = true
                } else { words.append(token) }
            case "@" where !body.isEmpty:
                if let d = date(from: body) {
                    draft.dueDate = d
                    if Calendar.current.isDateInToday(d) && !draft.statusWasExplicit {
                        draft.status = .today
                        draft.statusWasExplicit = true
                    }
                } else { words.append(token) }
            case "~" where !body.isEmpty:
                if let m = minutes(from: body) { draft.estimateMinutes = m } else { words.append(token) }
            case "+" where !body.isEmpty && !body.allSatisfy(\.isNumber):
                draft.assigneeName = body.replacingOccurrences(of: "-", with: " ")
            case "*" where !body.isEmpty:
                draft.sprintName = body.replacingOccurrences(of: "-", with: " ")
            default:
                words.append(token)
            }
        }

        draft.title = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return draft
    }

    static func priority(from raw: String) -> Priority? {
        switch raw.lowercased() {
        case "p1", "urgent", "u":       return .urgent
        case "p2", "high", "h":         return .high
        case "p3", "medium", "med", "m":return .medium
        case "p4", "low", "l":          return .low
        case "p0", "none":              return Priority.none
        default:                        return nil
        }
    }

    static func status(from raw: String) -> TaskStatus? {
        switch raw.lowercased() {
        case "today", "t":                        return .today
        case "doing", "wip", "progress", "active":return .inProgress
        case "blocked", "block", "b":             return .blocked
        case "backlog", "later", "bl":            return .backlog
        case "done", "d":                         return .done
        default:                                  return nil
        }
    }

    static func minutes(from raw: String) -> Int? {
        let lower = raw.lowercased()
        if lower.hasSuffix("h"), let v = Double(lower.dropLast()) { return Int(v * 60) }
        if lower.hasSuffix("m"), let v = Int(lower.dropLast()) { return v }
        if let v = Int(lower) { return v }
        return nil
    }

    static func date(from raw: String) -> Date? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let lower = raw.lowercased()

        switch lower {
        case "today", "tod":     return today
        case "tomorrow", "tom":  return cal.date(byAdding: .day, value: 1, to: today)
        case "yesterday":        return cal.date(byAdding: .day, value: -1, to: today)
        case "nextweek", "next": return cal.date(byAdding: .day, value: 7, to: today)
        default: break
        }

        let weekdays = ["sun": 1, "mon": 2, "tue": 3, "wed": 4, "thu": 5, "fri": 6, "sat": 7]
        if let target = weekdays[String(lower.prefix(3))] {
            var comps = DateComponents()
            comps.weekday = target
            return cal.nextDate(after: today, matching: comps, matchingPolicy: .nextTime)
        }

        // +3 → three days out
        if lower.hasPrefix("+"), let days = Int(lower.dropFirst()) {
            return cal.date(byAdding: .day, value: days, to: today)
        }

        let iso = DateFormatter()
        iso.dateFormat = "yyyy-MM-dd"
        if let d = iso.date(from: lower) { return d }
        iso.dateFormat = "dd-MM"
        if let d = iso.date(from: lower) {
            var comps = cal.dateComponents([.month, .day], from: d)
            comps.year = cal.component(.year, from: today)
            return cal.date(from: comps)
        }
        return nil
    }
}
