import SwiftUI
import SwiftData

private func folderCount(_ id: String, _ notes: [Note]) -> Int {
    id == "all" ? notes.count : notes.filter { $0.folder == id }.count
}

// MARK: - Sidebar (sidebar layout)

struct FolderSidebar: View {
    let notes: [Note]
    private let app = SlateState.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SectionLabel(text: "Folders").padding(.horizontal, 14).padding(.vertical, 6)
            ForEach(app.folders, id: \.id) { f in
                let on = app.folder == f.id
                Button { app.folder = f.id } label: {
                    HStack {
                        Text(f.name).font(.app(14, on ? .bold : .regular))
                        Spacer()
                        Text("\(folderCount(f.id, notes))").font(.app(12)).foregroundStyle(Tok.text.opacity(0.55))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                }
                .buttonStyle(Chrome(fill: on ? Tok.surface : .clear, hover: Tok.surface))
            }

            Spacer(minLength: 12)

            // Who's using this Mac — Slate has no account of its own.
            let name = NSFullUserName()
            HStack(spacing: 10) {
                Text(name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased())
                    .font(.app(12, .bold))
                    .frame(width: 30, height: 30)
                    .background(Tok.accent2(300), in: Circle())
                    .foregroundStyle(Tok.accent2(900))
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.app(13, .semibold)).lineLimit(1)
                    Text("Notes on this Mac").font(.app(11.5)).foregroundStyle(Tok.text.opacity(0.6)).lineLimit(1)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tok.neutral(100), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .padding(.vertical, 6).padding(.horizontal, 2)
    }
}

// MARK: - Folder dropdown

struct FolderMenu: View {
    let notes: [Note]
    private let app = SlateState.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(app.folders, id: \.id) { f in
                let on = app.folder == f.id
                Button { app.folder = f.id; app.folderOpen = false } label: {
                    HStack(spacing: 10) {
                        Text(f.name).font(.app(14, on ? .bold : .regular)).lineLimit(1)
                        Spacer(minLength: 0)
                        Text("\(folderCount(f.id, notes))").font(.app(12, .medium)).foregroundStyle(Tok.text.opacity(0.6))
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(on ? Tok.accent(700) : .clear).frame(width: 14)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                }
                .buttonStyle(Chrome(fill: on ? Tok.surface : .clear, hover: Tok.surface, radius: 16))
            }
            Rectangle().fill(Tok.divider).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4)
            Button { app.addFolder() } label: {
                Label("New folder", systemImage: "plus").font(.app(14, .semibold))
                    .foregroundStyle(Tok.accent(700))
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(Chrome(hover: Tok.accent.opacity(0.12), radius: 16))
        }
        .padding(8)
        .frame(width: 240)
        .floating(24)
    }
}

// MARK: - Notes list

struct NotesList: View {
    let notes: [Note]
    /// The folder dropdown as the title; the sidebar layout lists folders in its own column.
    let showPills: Bool
    @FocusState private var searchFocused: Bool
    private let app = SlateState.shared

    private var query: String { app.search.trimmingCharacters(in: .whitespaces) }

    private var shown: [Note] {
        notes.filter { (app.folder == "all" || $0.folder == app.folder) && $0.matches(query) }
            .sorted { ($0.isPinned ? 1 : 0, $0.updatedAt) > ($1.isPinned ? 1 : 0, $1.updatedAt) }
    }

    var body: some View {
        let shown = shown
        VStack(alignment: .leading, spacing: 0) {
            if showPills {
                // The title is the folder picker.
                HStack(spacing: 8) {
                    Button { app.folderOpen.toggle() } label: {
                        HStack(spacing: 8) {
                            Text(app.folderName(app.folder)).font(.heading(24)).lineLimit(1)
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold))
                                .rotationEffect(.degrees(app.folderOpen ? 180 : 0))
                                .animation(.easeOut(duration: 0.15), value: app.folderOpen)
                        }
                        .padding(.horizontal, 12).frame(height: 40)
                    }
                    .buttonStyle(Chrome(fill: Tok.surface, hover: Tok.neutral(200), pressed: Tok.accent(100)))
                    Spacer(minLength: 0)
                    count(shown.count)
                }
                .padding(.leading, 2).padding(.trailing, 8).padding(.bottom, 4)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(app.folderName(app.folder)).font(.heading(26))
                    Spacer()
                    count(shown.count)
                }
                .padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 10)
            }

            searchField.padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 2)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, n in
                        if i == 0 || n.isPinned != shown[i - 1].isPinned {
                            SectionLabel(text: n.isPinned ? "Pinned" : "Notes")
                                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4)
                        }
                        row(n)
                    }
                    if shown.isEmpty {
                        Text(query.isEmpty ? "No notes in this folder yet." : "No matches for “\(query)”.")
                            .foregroundStyle(Tok.text.opacity(0.6))
                            .padding(.horizontal, 14).padding(.vertical, 24)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 2).padding(.bottom, 8)
                .animation(.snappy(duration: 0.3), value: shown.map(\.id))
            }
        }
        .onChange(of: app.focusSearch) {
            guard app.focusSearch else { return }
            searchFocused = true
            app.focusSearch = false
        }
    }

    /// Filters this list as you type. ⌘K jumps here, Esc clears it.
    private var searchField: some View {
        @Bindable var app = app
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Tok.muted)
            TextField("Search", text: $app.search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onExitCommand { app.search = ""; searchFocused = false }
            if app.search.isEmpty {
                Text("⌘K").font(.app(11, .bold)).foregroundStyle(Tok.muted)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Tok.surface, in: Capsule())
                    .transition(.opacity)
            } else {
                Button { app.search = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Tok.muted)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.leading, 12).padding(.trailing, 8).frame(height: 34)
        .background(Tok.neutral(100), in: Capsule())
        .overlay(Capsule().strokeBorder(searchFocused ? Tok.accent.opacity(0.6) : Tok.divider))
        .animation(.easeOut(duration: 0.15), value: app.search.isEmpty)
        .animation(.easeOut(duration: 0.15), value: searchFocused)
    }

    private func count(_ n: Int) -> some View {
        Text("\(n) \(n == 1 ? "note" : "notes")").font(.app(12)).foregroundStyle(Tok.text.opacity(0.6))
    }

    private func row(_ n: Note) -> some View {
        Button { app.select(n) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(n.displayTitle).font(.app(14, .bold)).lineLimit(1)
                HStack(spacing: 8) {
                    Text(n.editedLabel).font(.app(12.5, .semibold))
                    Text(n.snippet).font(.app(12.5)).foregroundStyle(Tok.muted).lineLimit(1)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(Chrome(fill: n === app.note ? Tok.surface : .clear, hover: Tok.surface, radius: 22))
        // Right-click, or a two-finger tap on a trackpad.
        .contextMenu {
            Button(n.isPinned ? "Unpin" : "Pin", systemImage: n.isPinned ? "pin.slash" : "pin") {
                withAnimation(.snappy(duration: 0.3)) { n.isPinned.toggle() }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
                app.delete(n, next: notes.first { $0 !== n })
            }
        }
        .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)), removal: .opacity))
    }
}

// MARK: - Editor

struct NoteEditor: View {
    let notes: [Note]
    let showBack: Bool
    private let app = SlateState.shared

    var body: some View {
        // A ZStack, not a Group: switching notes crossfades the old body out
        // over the new one in the same spot.
        ZStack {
            if let note = app.note, !note.isDeleted {
                NoteBody(note: note, notes: notes, showBack: showBack).id(note.id)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Nothing open").font(.heading(25))
                    Text("Pick a note from the list or start a new one.").foregroundStyle(Tok.text.opacity(0.65))
                    PrimaryButton(title: "New note") { app.newNote() }
                }
                .padding(48)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panel()
    }
}

private struct NoteBody: View {
    @Bindable var note: Note
    let notes: [Note]
    let showBack: Bool
    @State private var bodyFocused = false
    @FocusState private var titleFocused: Bool
    private let app = SlateState.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if showBack {
                    Button { withAnimation(.snappy(duration: 0.3)) { app.editorOpen = false } } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                            Text("Notes").font(.app(14, .semibold))
                        }
                        .padding(.leading, 8).padding(.trailing, 12).frame(height: 34)
                        .foregroundStyle(Tok.accent(700))
                    }
                    .buttonStyle(Chrome(hover: Tok.accent.opacity(0.12)))
                }
                Text("Edited " + note.editedLabel).font(.app(12)).foregroundStyle(Tok.text.opacity(0.6))
                    .lineLimit(1).padding(.leading, 8)
                Spacer(minLength: 4)
                FormatBar()
                Rectangle().fill(Tok.divider).frame(width: 1, height: 18).padding(.horizontal, 6)
                ShareButton(text: note.shareText, subject: note.displayTitle)
                    .disabled(note.isEmpty)
                IconButton(symbol: note.isPinned ? "pin.fill" : "pin", help: note.isPinned ? "Unpin" : "Pin", size: 34,
                           fill: note.isPinned ? Tok.accent(100) : .clear,
                           tint: note.isPinned ? Tok.accent(800) : Tok.text) {
                    withAnimation(.snappy(duration: 0.3)) { note.isPinned.toggle() }
                }
                IconButton(symbol: "trash", help: "Delete note", size: 34) {
                    app.delete(note, next: notes.first { $0 !== note })
                }
            }
            .padding(.horizontal, 14).padding(.top, 12)

            VStack(alignment: .leading, spacing: 16) {
                TextField("Title", text: $note.title, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.heading(34))
                    .focused($titleFocused)
                    .onSubmit { bodyFocused = true }
                BodyEditor(note: note, focus: $bodyFocused)
                    .overlay(alignment: .topLeading) {
                        if note.body.isEmpty {
                            Text("Start writing…").font(.app(16)).foregroundStyle(Tok.text.opacity(0.4))
                                .allowsHitTesting(false)
                        }
                    }
            }
            .padding(.horizontal, 44).padding(.top, 14).padding(.bottom, 24)
        }
        // A fresh note is ready to type into.
        // Deferred: set while the view is still being placed, focus is dropped.
        .onAppear { if note.isEmpty { DispatchQueue.main.async { titleFocused = true } } }
        .onChange(of: note.title) { note.touch() }
        .onChange(of: note.body) { note.touch() }
        .onChange(of: note.styles) { note.touch() }
    }
}
