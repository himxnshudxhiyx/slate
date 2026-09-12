import SwiftUI

enum TaskStatus: String, CaseIterable, Codable, Identifiable, Hashable {
    case backlog, today, inProgress, blocked, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .backlog:    return "Backlog"
        case .today:      return "Today"
        case .inProgress: return "In Progress"
        case .blocked:    return "Blocked"
        case .done:       return "Done"
        }
    }

    var symbol: String {
        switch self {
        case .backlog:    return "tray"
        case .today:      return "sun.max"
        case .inProgress: return "bolt.fill"
        case .blocked:    return "exclamationmark.octagon"
        case .done:       return "checkmark.circle"
        }
    }

    var tint: Color {
        switch self {
        case .backlog:    return .secondary
        case .today:      return .blue
        case .inProgress: return .orange
        case .blocked:    return .red
        case .done:       return .green
        }
    }

    /// Columns shown on the board, left to right.
    static var boardOrder: [TaskStatus] { [.backlog, .today, .inProgress, .blocked, .done] }
}

enum Priority: Int, CaseIterable, Codable, Identifiable, Hashable {
    case none = 0, low, medium, high, urgent

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .none:   return "No priority"
        case .low:    return "Low"
        case .medium: return "Medium"
        case .high:   return "High"
        case .urgent: return "Urgent"
        }
    }

    var short: String {
        switch self {
        case .none:   return "—"
        case .low:    return "P4"
        case .medium: return "P3"
        case .high:   return "P2"
        case .urgent: return "P1"
        }
    }

    var tint: Color {
        switch self {
        case .none:   return .secondary
        case .low:    return .teal
        case .medium: return .blue
        case .high:   return .orange
        case .urgent: return .red
        }
    }
}
