import SwiftUI
import AppKit

/// A formatting command. Sent up the responder chain, so the Format menu and
/// the editor's toolbar both reach whichever note body has the caret.
enum Format: Equatable {
    case bold, italic, underline, strike
    /// `nil` puts the text back to its default.
    case color(String?)
    case highlight(String?)
    case list(ListKind)

    func send() {
        NSApp.sendAction(#selector(SlateTextView.applyFormat(_:)), to: nil, from: FormatRequest(self))
    }
}

final class FormatRequest: NSObject {
    let format: Format
    init(_ format: Format) { self.format = format }
}

/// The note body: an NSTextView, because SwiftUI's TextEditor can't intercept
/// Return (lists need to) or hold bold, colour and highlight.
struct BodyEditor: NSViewRepresentable {
    let note: Note
    /// Set to true to put the caret here; cleared once done.
    @Binding var focus: Bool

    func makeCoordinator() -> Coordinator { Coordinator(note: note) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = SlateTextView(frame: .zero)
        view.delegate = context.coordinator
        context.coordinator.view = view
        view.isRichText = true
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.insertionPointColor = Tok.nsAccent
        view.selectedTextAttributes = [.backgroundColor: Tok.nsAccent.withAlphaComponent(0.3)]
        view.linkTextAttributes = [.foregroundColor: Tok.nsLink,
                                   .underlineStyle: NSUnderlineStyle.single.rawValue,
                                   .cursor: NSCursor.pointingHand]
        view.textStorage?.setAttributedString(RichText.attributed(note.body, runs: RichText.decode(note.styles)))
        view.markLinks()
        view.typingAttributes = RichText.base

        let scroll = NSScrollView()
        scroll.documentView = view
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? SlateTextView else { return }
        // Only when the note changed under us — never echo our own typing back,
        // including typing not saved to the note yet.
        if !context.coordinator.unsaved, view.string != note.body {
            view.textStorage?.setAttributedString(RichText.attributed(note.body, runs: RichText.decode(note.styles)))
            view.markLinks()
        }
        if focus {
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
                focus = false
            }
        }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) { coordinator.save() }

    /// Typing stays in the text view and reaches the note once you pause.
    /// Writing the note on every keystroke re-rendered the whole window — list,
    /// sort, previews — and that was the lag while typing.
    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        let note: Note
        weak var view: SlateTextView?
        private var pending: Task<Void, Never>?
        /// The body last typed into. Anything that reads or swaps notes calls
        /// `save()` on it first, so a pause is never needed for correctness.
        static weak var active: Coordinator?

        init(note: Note) { self.note = note }

        var unsaved: Bool { pending != nil }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? SlateTextView else { return }
            view.renumberLists()
            Self.active = self
            pending?.cancel()
            // Empty ↔ not empty saves at once, so the placeholder keeps up.
            if view.string.isEmpty != note.body.isEmpty { save(); return }
            pending = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { self?.save() }
            }
        }

        func save() {
            pending?.cancel()
            pending = nil
            guard let view, let storage = view.textStorage, !note.isDeleted else { return }
            view.markLinks()
            if note.body != view.string { note.body = view.string }
            let styles = RichText.encode(RichText.runs(in: storage))
            if note.styles != styles { note.styles = styles }
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            let caret = view.selectedRange()
            guard caret.length == 0 else { return false }

            let string = view.string as NSString
            var line = string.lineRange(for: NSRange(location: caret.location, length: 0))
            if line.length > 0, string.character(at: NSMaxRange(line) - 1) == 10 { line.length -= 1 }   // drop "\n"

            guard let (action, markerLength) = ListContinuation.onReturn(string.substring(with: line)),
                  caret.location >= line.location + markerLength else { return false }

            // insertText keeps it a normal, undoable edit.
            switch action {
            case .continueList(let prefix): view.insertText("\n" + prefix, replacementRange: caret)
            case .endList:                  view.insertText("", replacementRange: line)
            }
            return true
        }
    }
}

/// The body's text view: formatting commands, and plain-text paste so a
/// note keeps its own look whatever it's pasted from.
final class SlateTextView: NSTextView {

    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }

    // MARK: - Links

    /// Underlines every web address and makes it clickable — a click opens
    /// it in the browser (NSTextView's own link handling). Display only: it
    /// doesn't touch the text or the undo stack, and links aren't saved.
    func markLinks() {
        guard let storage = textStorage else { return }
        let all = NSRange(location: 0, length: storage.length)
        let links = RichText.links(in: string)
        var current: [(range: NSRange, url: URL)] = []
        storage.enumerateAttribute(.link, in: all) { value, range, _ in
            if let url = value as? URL { current.append((range, url)) }
        }
        // Touching the storage relays out the whole note; skip it when nothing changed.
        guard !current.elementsEqual(links, by: { $0.range == $1.range && $0.url == $1.url }) else { return }
        storage.beginEditing()
        storage.removeAttribute(.link, range: all)
        for link in links { storage.addAttribute(.link, value: link.url, range: link.range) }
        storage.endEditing()
    }

    // MARK: - Renumbering

    private var renumbering = false

    /// Keeps numbered and roman lists counting in order after any edit —
    /// cut item v and the vi below it becomes v. Runs inside the edit's own
    /// event, so one ⌘Z undoes the cut and the renumbering together.
    func renumberLists() {
        // Undo and redo put back text that was already numbered; renumbering
        // midway through replaying them scrambles it ("iii. d" → "iiv.d").
        guard !renumbering, undoManager?.isUndoing != true, undoManager?.isRedoing != true,
              let storage = textStorage else { return }
        let lines = string.components(separatedBy: "\n")
        let edits = ListContinuation.renumber(lines)
        guard !edits.isEmpty else { return }

        var starts: [Int] = [], at = 0
        for line in lines { starts.append(at); at += line.utf16.count + 1 }

        renumbering = true
        defer { renumbering = false }
        var caret = selectedRange()
        for edit in edits.reversed() {
            let range = NSRange(location: starts[edit.line] + edit.offset, length: edit.length)
            guard shouldChangeText(in: range, replacementString: edit.with) else { continue }
            storage.replaceCharacters(in: range, with: edit.with)   // keeps the number's own formatting
            didChangeText()
            if NSMaxRange(range) <= caret.location { caret.location += edit.with.utf16.count - edit.length }
        }
        setSelectedRange(caret)
    }

    @objc func applyFormat(_ sender: Any?) {
        guard let format = (sender as? FormatRequest)?.format else { return }
        if case .list(let style) = format { applyList(style) } else { applyInline(format) }
    }

    // MARK: - Bold, italic, underline, strikethrough, colour, highlight

    private func applyInline(_ format: Format) {
        let range = selectedRange()
        // Nothing selected: the format applies to what you type next.
        guard range.length > 0, let storage = textStorage else {
            typingAttributes = Self.applying(format, to: typingAttributes, on: !Self.has(format, typingAttributes))
            return
        }
        // Toggle: if every character already has it, take it off.
        var all = true
        storage.enumerateAttributes(in: range) { attrs, _, stop in
            if !Self.has(format, attrs) { all = false; stop.pointee = true }
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        storage.enumerateAttributes(in: range) { attrs, sub, _ in
            storage.setAttributes(Self.applying(format, to: attrs, on: !all), range: sub)
        }
        storage.endEditing()
        didChangeText()
    }

    private static func has(_ format: Format, _ attrs: [NSAttributedString.Key: Any]) -> Bool {
        switch format {
        case .bold:      return RichText.isBold(attrs[.font] as? NSFont)
        case .italic:    return RichText.isItalic(attrs[.font] as? NSFont)
        case .underline: return (attrs[.underlineStyle] as? Int ?? 0) != 0
        case .strike:    return (attrs[.strikethroughStyle] as? Int ?? 0) != 0
        // Colours aren't toggles: picking one always applies it.
        case .color, .highlight, .list: return false
        }
    }

    private static func applying(_ format: Format, to attrs: [NSAttributedString.Key: Any], on: Bool) -> [NSAttributedString.Key: Any] {
        var a = attrs
        let font = a[.font] as? NSFont
        switch format {
        case .bold:
            a[.font] = RichText.font(bold: on, italic: RichText.isItalic(font))
        case .italic:
            a[.font] = RichText.font(bold: RichText.isBold(font), italic: on)
        case .underline:
            a[.underlineStyle] = on ? NSUnderlineStyle.single.rawValue : nil
        case .strike:
            a[.strikethroughStyle] = on ? NSUnderlineStyle.single.rawValue : nil
        case .color(let key):
            let c = key.flatMap { k in RichText.colors.first { $0.key == k } }
            a[.foregroundColor] = c?.color ?? Tok.nsText
            a[.slateColor] = c?.key
        case .highlight(let key):
            let h = key.flatMap { k in RichText.highlights.first { $0.key == k } }
            a[.backgroundColor] = h?.color
            a[.slateHighlight] = h?.key
        case .list:
            break
        }
        return a
    }

    // MARK: - Lists

    /// Puts a list marker on every line the selection touches (or the caret's
    /// line), replacing any marker already there — one undo step.
    private func applyList(_ style: ListKind) {
        // The edits below are worked out up front; renumbering between them
        // would move the lines they point at.
        renumbering = true
        defer { renumbering = false }
        let ns = string as NSString
        let block = ns.lineRange(for: selectedRange())
        let text = ns.substring(with: block)
        var lines = text.components(separatedBy: "\n")
        if text.hasSuffix("\n") { lines.removeLast() }

        let edits = ListContinuation.apply(style, to: lines)
        var starts: [Int] = [], at = block.location
        for line in lines { starts.append(at); at += line.utf16.count + 1 }

        undoManager?.beginUndoGrouping()
        var delta = 0
        for (i, edit) in edits.enumerated().reversed() where !(edit.replace == 0 && edit.with.isEmpty) {
            let range = NSRange(location: starts[i], length: edit.replace)
            guard shouldChangeText(in: range, replacementString: edit.with) else { continue }
            textStorage?.replaceCharacters(in: range, with: NSAttributedString(string: edit.with, attributes: RichText.base))
            didChangeText()
            delta += edit.with.utf16.count - edit.replace
        }
        undoManager?.endUndoGrouping()

        let length = block.length + delta - (text.hasSuffix("\n") ? 1 : 0)
        setSelectedRange(lines.count == 1 ? NSRange(location: block.location + max(length, 0), length: 0)
                                          : NSRange(location: block.location, length: max(length, 0)))
    }
}

/// Lists, bold, italic, underline, strikethrough, colour and highlight — the
/// same commands as the Format menu, for the note with the caret in it.
struct FormatBar: View {
    var body: some View {
        HStack(spacing: 2) {
            menu("list.bullet", help: "List") {
                ForEach(ListKind.allCases, id: \.self) { style in
                    Button(style.title) { Format.list(style).send() }
                }
            }
            button("bold", help: "Bold (⌘B)", .bold)
            button("italic", help: "Italic (⌘I)", .italic)
            button("underline", help: "Underline (⌘U)", .underline)
            button("strikethrough", help: "Strikethrough (⇧⌘X)", .strike)
            menu("paintbrush.pointed", help: "Text colour") {
                Button("Default") { Format.color(nil).send() }
                Divider()
                ForEach(RichText.colors, id: \.key) { c in Button(c.name) { Format.color(c.key).send() } }
            }
            menu("highlighter", help: "Highlight") {
                ForEach(RichText.highlights, id: \.key) { h in Button(h.name) { Format.highlight(h.key).send() } }
                Divider()
                Button("No highlight") { Format.highlight(nil).send() }
            }
        }
    }

    private func button(_ symbol: String, help: String, _ format: Format) -> some View {
        IconButton(symbol: symbol, help: help, size: 30) { format.send() }
    }

    private func menu<Content: View>(_ symbol: String, help: String, @ViewBuilder _ items: () -> Content) -> some View {
        Menu { items() } label: {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(Chrome())
        .menuIndicator(.hidden)
        .fixedSize()
        .help(help)
    }
}
