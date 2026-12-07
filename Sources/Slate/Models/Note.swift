import Foundation
import SwiftData

@Model
final class Note {
    var title: String = ""
    var body: String = ""
    var tags: [String] = []
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// A folder id from `SlateState.folders`, never "all" itself.
    var folder: String = "personal"
    /// Bold, colours, highlights… as `StyleRun`s over `body`. `body` stays
    /// plain text, so search, share and previews never need to decode this.
    var styles: Data?

    init(title: String = "", body: String = "") {
        self.title = title
        self.body = body
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    /// What to show in the list. An untitled note borrows its first line rather
    /// than sitting there as "Untitled" while you type.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }

        let firstLine = body
            .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true)
            .first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return firstLine.isEmpty ? "New note" : String(firstLine.prefix(60))
    }

    /// One line of preview: the first line with words in it, list dash
    /// dropped. An untitled note's first line is already its title, so skip it.
    var snippet: String {
        var lines = body.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "-" }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !lines.isEmpty {
            lines.removeFirst()
        }
        guard let first = lines.first else { return "No additional text" }
        return first.hasPrefix("- ") ? String(first.dropFirst(2)) : first
    }

    /// "10:42 AM", "Yesterday", "Tue", "Oct 9" — how recently it changed.
    var editedLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(updatedAt) { return updatedAt.formatted(date: .omitted, time: .shortened) }
        if cal.isDateInYesterday(updatedAt) { return "Yesterday" }
        let days = cal.dateComponents([.day], from: updatedAt, to: Date()).day ?? 99
        return days < 6 ? updatedAt.formatted(.dateTime.weekday(.abbreviated))
                        : updatedAt.formatted(.dateTime.month(.abbreviated).day())
    }

    /// What Share sends: the title, a blank line, then the body.
    var shareText: String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return [title, body].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func matches(_ query: String) -> Bool {
        let needle = query.lowercased()
        guard !needle.isEmpty else { return true }
        return title.lowercased().contains(needle)
            || body.lowercased().contains(needle)
            || tags.contains { $0.contains(needle) }
    }

    func touch() { updatedAt = Date() }
}
