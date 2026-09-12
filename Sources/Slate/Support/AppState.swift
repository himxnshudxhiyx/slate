import SwiftUI
import SwiftData

enum SidebarSection: Hashable {
    case today, board, calendar, all, sprints, team, done, standup, notes, project
    case tag(String)

    var title: String {
        switch self {
        case .today:        return "Today"
        case .board:        return "Board"
        case .calendar:     return "Calendar"
        case .all:          return "All Tasks"
        case .sprints:      return "Sprints"
        case .team:         return "Team"
        case .done:         return "Archive"
        case .standup:      return "Standup"
        case .notes:        return "Notes"
        case .project:      return "Project"
        case .tag(let t):   return "#\(t)"
        }
    }

    var symbol: String {
        switch self {
        case .today:   return "sun.max"
        case .board:   return "rectangle.split.3x1"
        case .calendar: return "calendar"
        case .all:     return "tray.full"
        case .sprints: return "flag.checkered"
        case .team:    return "person.2"
        case .done:    return "archivebox"
        case .standup: return "text.bubble"
        case .notes:   return "note.text"
        case .project: return "point.3.connected.trianglepath.dotted"
        case .tag:     return "number"
        }
    }
}

@Observable
@MainActor
final class AppState {
    /// Shared so menu commands can drive navigation.
    static let shared = AppState()

    var section: SidebarSection = .today
    var selection: TaskItem?
    var showEditor = false
    var search = ""

    /// Selecting a task opens the editor dialog.
    func select(_ task: TaskItem?) {
        selection = task
        showEditor = task != nil
    }

    func closeEditor() {
        showEditor = false
        selection = nil
    }
}

enum Theme {
    static let cardRadius: CGFloat = 10
    static let columnWidth: CGFloat = 288

    /// One horizontal inset for every pane header, row, body and footer.
    /// Notes previously used seven different values in a single view, which is
    /// what made the columns look ragged.
    static let gutter: CGFloat = 16
    /// Rows carry their own inset so their hover background has breathing room
    /// without touching the pane edge.
    static let rowInset: CGFloat = 8

    /// Where text actually starts inside a padded page: the container's gutter
    /// plus the row's own inset. Headings and section labels use this so their
    /// text shares an origin with the row text beneath them — that relationship
    /// is what makes a column look aligned, not the numbers matching.
    static var textInset: CGFloat { gutter + rowInset }

    /// Interior padding of a card — a board card, a person card, a detail box.
    static let cardPadding: CGFloat = 9
    /// Smallest width each pane can take before the window stops shrinking.
    static let listPaneMin: CGFloat = 200
    /// A tree row carries a type pill, a count, a status pill and an id, so it
    /// needs more room than a plain list before things start wrapping.
    static let treePaneMin: CGFloat = 270
    static let detailPaneMin: CGFloat = 320
}
