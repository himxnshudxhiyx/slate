import Foundation

enum ListKind: String, CaseIterable {
    case numbered, roman, bulleted, dashed

    var title: String {
        switch self {
        case .numbered: return "1. Numbered"
        case .roman:    return "i. Roman"
        case .bulleted: return "• Bulleted"
        case .dashed:   return "– Dashed"
        }
    }

    func marker(_ n: Int) -> String {
        switch self {
        case .numbered: return "\(n)."
        case .roman:    return ListContinuation.toRoman(n) + "."
        case .bulleted: return "•"
        case .dashed:   return "-"
        }
    }
}

/// Lists in plain text, the way Apple Notes does them.
///
/// Return continues a list: `1.` → `2.`, `i.` → `ii.`, `- ` → `- `. Return on
/// an empty item ends the list — except on a first item (`1.`, `i.`), which is
/// how a list starts: type `1.`, press Return, get `2.`.
enum ListContinuation {
    enum Action: Equatable {
        /// Start a new line with this prefix (indent + marker + space).
        case continueList(String)
        /// Clear the empty item, leaving a plain line.
        case endList
    }

    /// A list marker at the start of a line.
    struct Marker {
        let indent: String
        let style: ListKind
        /// The marker that comes after this one.
        let next: String
        /// `1.` or `i.` — the first item of a list.
        let first: Bool
        /// Indent + marker + its space, in UTF-16 units.
        let length: Int
        let content: Substring
        /// A numbered or roman item's number, its "." or ")", and whether
        /// it's in capitals — what renumbering needs to rewrite it.
        var value: Int?
        var sep: Character = "."
        var upper = false
        /// The number and its separator as written ("12.", "IV)"), in UTF-16 units.
        var numberLength = 0

        /// This item's marker with a different number: "vi." → "v.".
        func marker(numbered n: Int) -> String {
            let token = style == .roman ? (upper ? ListContinuation.toRoman(n).uppercased() : ListContinuation.toRoman(n)) : "\(n)"
            return token + String(sep)
        }
    }

    static func marker(in line: String) -> Marker? {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        var rest = Substring(line.dropFirst(indent.count))
        let style: ListKind, next: String
        var first = false
        var value: Int?, separator: Character = ".", upper = false, numberLength = 0

        if let c = rest.first, "-*•".contains(c) {
            style = c == "-" ? .dashed : .bulleted
            next = String(c)
            rest = rest.dropFirst()
            // A bare "-" with no space is just a dash.
            guard rest.first == " " else { return nil }
        } else {
            let token = String(rest.prefix { $0.isASCII && ($0.isNumber || "ivxIVX".contains($0)) })
            let after = rest.dropFirst(token.count)
            guard !token.isEmpty, token.count <= 6, let sep = after.first, sep == "." || sep == ")" else { return nil }

            separator = sep
            numberLength = token.utf16.count + 1
            if let n = Int(token) {
                style = .numbered
                next = "\(n + 1)\(sep)"
                first = n == 1
                value = n
            } else if token == token.lowercased() || token == token.uppercased(),
                      let n = fromRoman(token.lowercased()) {
                style = .roman
                let roman = toRoman(n + 1)
                next = (token == token.lowercased() ? roman : roman.uppercased()) + String(sep)
                first = n == 1
                value = n
                upper = token != token.lowercased()
            } else {
                return nil
            }
            rest = after.dropFirst()
            // A marker is followed by a space or ends the line: "1.5 GB" is prose.
            guard rest.isEmpty || rest.first == " " else { return nil }
        }

        let spaced = rest.first == " "
        let content = spaced ? rest.dropFirst() : rest
        return Marker(indent: indent, style: style, next: next, first: first,
                      length: line.utf16.count - content.utf16.count, content: content,
                      value: value, sep: separator, upper: upper, numberLength: numberLength)
    }

    /// Markers to rewrite so every run of numbered (or roman) items counts up
    /// from its first item — after a line is cut, "iv., vi." becomes
    /// "iv., v.". A run is consecutive lines of the same kind at the same
    /// indent; items indented deeper (a sub-list) sit inside it without
    /// breaking it. A blank line, plain line or other kind of list ends it.
    /// Each edit is a line index and the UTF-16 range of the old number
    /// within that line, so the rest of the line isn't touched.
    static func renumber(_ lines: [String]) -> [(line: Int, offset: Int, length: Int, with: String)] {
        var out: [(Int, Int, Int, String)] = []
        // Open runs, outermost first: a sub-list is a deeper entry.
        var runs: [(style: ListKind, indent: Int, next: Int)] = []
        for (i, line) in lines.enumerated() {
            guard let m = marker(in: line) else { runs = []; continue }
            let indent = m.indent.count
            while let last = runs.last, last.indent > indent { runs.removeLast() }
            let sameLevel = runs.last?.indent == indent

            guard let value = m.value else {
                // A bullet at this level ends the numbered run here.
                if sameLevel { runs.removeLast() }
                continue
            }
            if sameLevel, let last = runs.last, last.style == m.style {
                let want = m.marker(numbered: last.next)
                let offset = m.indent.utf16.count
                let written = String(line.utf16.dropFirst(offset).prefix(m.numberLength)) ?? ""
                if written != want { out.append((i, offset, m.numberLength, want)) }
                runs[runs.count - 1].next += 1
            } else {
                if sameLevel { runs.removeLast() }
                runs.append((m.style, indent, value + 1))
            }
        }
        return out
    }

    /// What Return does at the end of `line` (the paragraph, without its
    /// newline). Return before `markerLength` is an ordinary Return.
    static func onReturn(_ line: String) -> (action: Action, markerLength: Int)? {
        guard let m = marker(in: line) else { return nil }
        let empty = m.content.trimmingCharacters(in: .whitespaces).isEmpty
        if empty && !m.first { return (.endList, m.length) }
        return (.continueList(m.indent + m.next + " "), m.length)
    }

    /// Turns `lines` into a `style` list, numbering the non-empty ones in
    /// order. If they're all that style already, it takes the markers off
    /// instead. Returns, per line, how much of its start to replace and with
    /// what — so the words themselves (and their formatting) aren't touched.
    static func apply(_ style: ListKind, to lines: [String]) -> [(replace: Int, with: String)] {
        let items = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        // On a blank line, start a list there.
        if items.isEmpty, lines.count == 1 {
            let indent = String(lines[0].prefix { $0 == " " || $0 == "\t" })
            return [(lines[0].utf16.count, indent + style.marker(1) + " ")]
        }
        let removing = !items.isEmpty && items.allSatisfy { marker(in: $0)?.style == style }
        var n = 0
        return lines.map { line in
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return (0, "") }
            let m = marker(in: line)
            let indent = m?.indent ?? String(line.prefix { $0 == " " || $0 == "\t" })
            let replace = m?.length ?? indent.utf16.count
            if removing { return (replace, indent) }
            n += 1
            return (replace, indent + style.marker(n) + " ")
        }
    }

    // MARK: - Roman numerals (i…xxxix is plenty for a list)

    private static let numerals: [(Int, String)] = [(10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")]

    static func toRoman(_ n: Int) -> String {
        var n = n, out = ""
        for (value, symbol) in numerals { while n >= value { out += symbol; n -= value } }
        return out
    }

    /// Only well-formed numerals: "iiii" isn't four, so it isn't a list.
    static func fromRoman(_ s: String) -> Int? {
        guard !s.isEmpty, s.allSatisfy({ "ivx".contains($0) }) else { return nil }
        var total = 0, rest = Substring(s)
        for (value, symbol) in numerals {
            while rest.hasPrefix(symbol) { total += value; rest = rest.dropFirst(symbol.count) }
        }
        return rest.isEmpty && toRoman(total) == s ? total : nil
    }
}
