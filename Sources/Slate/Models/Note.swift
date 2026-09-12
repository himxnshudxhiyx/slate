import Foundation
import SwiftData
import RegexBuilder

@Model
final class Note {
    var title: String = ""
    var body: String = ""
    var tags: [String] = []
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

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

    /// One line of preview, with the title's line dropped so it isn't repeated.
    var snippet: String {
        var lines = body.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !lines.isEmpty {
            lines.removeFirst()
        }
        let rest = lines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return String(rest.prefix(120))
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

    // MARK: - One text field, like Apple Notes

    /// Title and body as a single document: the first line is the title.
    var text: String {
        body.isEmpty ? title : title + "\n" + body
    }

    /// Splits the first line back out as the title and harvests #hashtags from
    /// the whole document, so there's no separate title or tag field to keep
    /// in sync with what you typed.
    func apply(text newText: String) {
        let parts = newText.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        title = parts.first.map(String.init) ?? ""
        body = parts.count > 1 ? String(parts[1]) : ""
        tags = Note.hashtags(in: newText)
        touch()
    }

    /// `#release` → "release". Numeric-only runs are skipped so "#412" stays
    /// prose rather than becoming a tag.
    static func hashtags(in text: String) -> [String] {
        var found: [String] = []
        for raw in text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }) {
            guard raw.hasPrefix("#") else { continue }
            let word = raw.dropFirst().filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            guard !word.isEmpty, !word.allSatisfy(\.isNumber) else { continue }
            let tag = word.lowercased()
            if !found.contains(tag) { found.append(tag) }
        }
        return found
    }

    /// The colour that identifies this note: its first tag if it has one, else
    /// a stable hue from the title, so a note keeps its colour as you edit it.
    var paletteKey: String {
        tags.first ?? (title.isEmpty ? "note" : title)
    }
}
