import SwiftUI
import SwiftData

/// The whole window: header, notes list and editor.
struct RootView: View {
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @AppStorage("layout") private var layout = PaneLayout.split
    @State private var launched = false
    private let app = SlateState.shared

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header
                main(narrow: geo.size.width < 760)
                    .opacity(launched ? 1 : 0)
                    .offset(y: launched ? 0 : 10)
            }
        }
        // The header shares the title bar's row with the traffic lights.
        .ignoresSafeArea(.container, edges: .top)
        .background(Tok.bg)
        .foregroundStyle(Tok.text)
        .font(.app(14))
        .overlay(alignment: .topLeading) { folderMenu }
        .overlay(alignment: .bottom) { toast }
        .background { shortcuts }
        .task {
            if app.note == nil { app.note = notes.first }
            withAnimation(.easeOut(duration: 0.4)) { launched = true }
        }
    }

    // MARK: - Header

    /// Right-aligned and 56pt tall, so it shares a line with the traffic lights.
    /// Behind it, a strip that drags and double-click-zooms the window like a
    /// title bar: the SwiftUI content laid over the real one swallows both.
    private var header: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            ThemeSwitch()
            Button { app.newNote() } label: {
                Image(systemName: "square.and.pencil").font(.system(size: 14, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glass(Circle(), interactive: true)
            .help("New note")
        }
        .frame(height: 56)
        .padding(.leading, 88).padding(.trailing, 20)
        .background(TitleBarStrip())
    }

    // MARK: - Panes

    /// Narrow windows show one pane at a time, list or editor.
    private func main(narrow: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if layout == .sidebar && !narrow {
                FolderSidebar(notes: notes).frame(width: 196)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            if !narrow || !app.editorOpen {
                NotesList(notes: notes, showPills: layout != .sidebar || narrow)
                    .frame(width: narrow ? nil : 300)
                    .frame(maxWidth: narrow ? .infinity : nil)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            if !narrow || app.editorOpen {
                NoteEditor(notes: notes, showBack: narrow)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
        .animation(.snappy(duration: 0.3), value: layout)
    }

    // MARK: - Overlays

    /// Hangs under the folder title, which always sits at the list's top-left.
    private var folderMenu: some View {
        ZStack(alignment: .topLeading) {
            if app.folderOpen {
                Color.clear.contentShape(Rectangle()).onTapGesture { app.folderOpen = false }
                FolderMenu(notes: notes).padding(.leading, 22).padding(.top, 56 + 48)
                    .transition(.scale(scale: 0.92, anchor: .topLeading).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: app.folderOpen)
    }

    @ViewBuilder
    private var toast: some View {
        if let text = app.toast {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy))
                    .frame(width: 22, height: 22)
                    .background(Tok.accent2, in: Circle())
                    .foregroundStyle(Tok.text)
                Text(text).font(.app(13.5, .semibold))
            }
            .padding(.leading, 14).padding(.trailing, 20).padding(.vertical, 12)
            .background(Tok.text, in: Capsule())
            .foregroundStyle(Tok.bg)
            .shadow(color: Tok.shadow, radius: 16, y: 12)
            .padding(.bottom, 28)
            .transition(.move(edge: .bottom).combined(with: .scale(scale: 0.9)).combined(with: .opacity))
        }
    }

    /// ⌘K jumps to the list's search field; Esc closes the folder menu.
    private var shortcuts: some View {
        ZStack {
            Button("") {
                withAnimation(.snappy(duration: 0.3)) { app.editorOpen = false }
                app.focusSearch = true
            }
            .keyboardShortcut("k")
            Button("") { app.folderOpen = false }
                .keyboardShortcut(.cancelAction)
        }
        .opacity(0).frame(width: 0, height: 0)
    }
}

/// Drags the window, and on double-click does what System Settings › Desktop
/// & Dock says a title-bar double-click does: zoom (the default) or minimise.
private struct TitleBarStrip: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Strip() }
    func updateNSView(_ view: NSView, context: Context) {}

    final class Strip: NSView {
        private var token: NSObjectProtocol?

        /// Nothing focused when the window opens: AppKit otherwise drops the
        /// caret into the first text field it finds (the search field).
        override func viewDidMoveToWindow() {
            guard let window, token == nil else { return }
            let clear = { DispatchQueue.main.async { window.makeFirstResponder(nil) } }
            if window.isKeyWindow { clear() }
            token = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification,
                                                           object: window, queue: .main) { [weak self] _ in
                clear()
                if let token = self?.token { NotificationCenter.default.removeObserver(token) }
            }
        }

        override func mouseDown(with event: NSEvent) {
            guard event.clickCount == 2 else { window?.performDrag(with: event); return }
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window?.performMiniaturize(nil)
            case "None": break
            default: window?.performZoom(nil)
            }
        }
    }
}
