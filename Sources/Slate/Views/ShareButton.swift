import SwiftUI
import AppKit

/// The system share menu with a Copy item first. SwiftUI's ShareLink can't add
/// items, so this drives NSSharingServicePicker directly.
struct ShareButton: View {
    let text: String
    let subject: String
    @State private var picker = SharePicker()

    var body: some View {
        Button { picker.show(text, subject: subject) } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 13.6, weight: .semibold))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(Chrome())
        .background(Anchor(picker: picker))
        .help("Share")
    }

    /// The NSView the menu hangs from.
    private struct Anchor: NSViewRepresentable {
        let picker: SharePicker
        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            picker.anchor = view
            return view
        }
        func updateNSView(_ view: NSView, context: Context) { picker.anchor = view }
    }
}

final class SharePicker: NSObject, NSSharingServicePickerDelegate {
    weak var anchor: NSView?
    private var text = ""
    private var subject = ""

    func show(_ text: String, subject: String) {
        guard let anchor else { return }
        self.text = text
        self.subject = subject
        let picker = NSSharingServicePicker(items: [text])
        picker.delegate = self
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, sharingServicesForItems items: [Any],
                              proposedSharingServices proposed: [NSSharingService]) -> [NSSharingService] {
        let copy = NSSharingService(title: "Copy",
                                    image: NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copy") ?? NSImage(),
                                    alternateImage: nil) { [text] in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            Task { @MainActor in SlateState.shared.flash("Copied to clipboard") }
        }
        return [copy] + proposed
    }

    /// Mail takes the note's title as its subject.
    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        service?.subject = subject
    }
}
