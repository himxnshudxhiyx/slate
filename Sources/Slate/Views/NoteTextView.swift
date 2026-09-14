import SwiftUI
import AppKit

/// One text view where the first line is the title.
///
/// SwiftUI's `TextEditor` applies a single font to the whole document, so
/// styling only the first line needs an `NSTextView` underneath. Attributes are
/// reapplied after every edit because the title moves whenever the first line
/// is split or joined.
struct NoteTextView: NSViewRepresentable {
    @Binding var text: String
    var accent: Color

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let textView = scroll.documentView as? NSTextView else { return scroll }

        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        textView.textContainerInset = NSSize(width: 0, height: 10)
        textView.textContainer?.lineFragmentPadding = 0
        textView.string = text
        context.coordinator.style(textView, accent: accent)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? NSTextView else { return }
        context.coordinator.parent = self

        // Skip our own edit coming back normalised — see `Coordinator.echoed`.
        if textView.string != text && text != context.coordinator.echoed {
            let selected = textView.selectedRange()
            textView.string = text
            textView.setSelectedRange(NSRange(location: min(selected.location, text.utf16.count), length: 0))
        }
        context.coordinator.style(textView, accent: accent)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteTextView

        /// What the binding handed back after our last edit. `Note` stores a
        /// title and body, so "Title⏎" comes back as "Title" — there's no body
        /// yet for the newline to live in. Writing that back into the view ate
        /// every Return on the title line, so you could never reach the body.
        var echoed: String?

        init(_ parent: NoteTextView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            echoed = parent.text
            style(textView, accent: parent.accent)
        }

        /// First paragraph gets the title face; everything after it is body.
        func style(_ textView: NSTextView, accent: Color) {
            guard let storage = textView.textStorage else { return }

            let full = textView.string as NSString
            let firstBreak = full.range(of: "\n")
            let titleRange = firstBreak.location == NSNotFound
                ? NSRange(location: 0, length: full.length)
                : NSRange(location: 0, length: firstBreak.location)

            let titleFont = NSFont(name: "Poppins-SemiBold", size: 21)
                ?? .systemFont(ofSize: 21, weight: .semibold)
            let bodyFont = NSFont(name: "Poppins-Regular", size: 13) ?? .systemFont(ofSize: 13)
            let accentColor = NSColor(accent)

            storage.beginEditing()
            storage.setAttributes([.font: bodyFont, .foregroundColor: NSColor.labelColor],
                                  range: NSRange(location: 0, length: full.length))
            if titleRange.length > 0 {
                let paragraph = NSMutableParagraphStyle()
                paragraph.paragraphSpacing = 8
                storage.setAttributes([.font: titleFont,
                                       .foregroundColor: accentColor,
                                       .paragraphStyle: paragraph],
                                      range: titleRange)
            }
            storage.endEditing()

            // So the next character typed picks up the right face.
            let caret = textView.selectedRange().location
            let inTitle = caret <= titleRange.length
            textView.typingAttributes = [
                .font: inTitle ? titleFont : bodyFont,
                .foregroundColor: inTitle ? accentColor : NSColor.labelColor
            ]
            textView.insertionPointColor = accentColor
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            style(textView, accent: parent.accent)
        }
    }
}
