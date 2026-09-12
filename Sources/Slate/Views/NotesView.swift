import SwiftUI
import SwiftData

/// Freeform notes, kept apart from the notes field on a task: this is for
/// thinking that doesn't belong to any one piece of work.
struct NotesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]

    @State private var selected: Note?
    @State private var search = ""

    private var filtered: [Note] {
        notes.filter { $0.matches(search) }
    }

    private var pinned: [Note] { filtered.filter(\.isPinned) }
    private var unpinned: [Note] { filtered.filter { !$0.isPinned } }

    var body: some View {
        HSplitView {
            list.frame(minWidth: Theme.listPaneMin, idealWidth: 280, maxWidth: 380)
            editor.frame(minWidth: Theme.detailPaneMin)
        }
        .navigationTitle("Notes")
        .onAppear { if selected == nil { selected = notes.first } }
    }

    // MARK: - List

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.app(10)).foregroundStyle(.secondary)
                TextField("Search notes", text: $search)
                    .textFieldStyle(.plain)
                    .font(.app(11.5))
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.app(10))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                }
                Button(action: newNote) { Image(systemName: "square.and.pencil") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("New note")
            }
            .padding(.horizontal, Theme.gutter).padding(.vertical, 10)

            Divider()

            if filtered.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: notes.isEmpty ? "note.text" : "magnifyingglass")
                        .font(.app(20)).foregroundStyle(.tertiary)
                    Text(notes.isEmpty ? "No notes yet" : "Nothing matches")
                        .font(.app(12)).foregroundStyle(.secondary)
                    if notes.isEmpty {
                        Button("New note", action: newNote).controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if !pinned.isEmpty {
                            sectionLabel("Pinned")
                            ForEach(pinned) { row($0) }
                            if !unpinned.isEmpty { sectionLabel("Notes") }
                        }
                        ForEach(unpinned) { row($0) }
                    }
                    .padding(.horizontal, Theme.gutter - Theme.rowInset)
                    .padding(.vertical, 6)
                }
            }
        }
        .background(.quaternary.opacity(0.22))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.app(9, .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.5)
            .padding(.horizontal, Theme.rowInset + 3).padding(.top, 8).padding(.bottom, 3)
    }

    private func row(_ note: Note) -> some View {
        NoteRow(note: note, isSelected: selected?.persistentModelID == note.persistentModelID)
            .onTapGesture { selected = note }
            .contextMenu {
                Button(note.isPinned ? "Unpin" : "Pin") {
                    note.isPinned.toggle()
                    note.touch()
                    TaskEngine.save(context)
                }
                Divider()
                Button("Delete", role: .destructive) { delete(note) }
            }
    }

    // MARK: - Editor

    @ViewBuilder
    private var editor: some View {
        if let note = selected {
            NoteEditor(note: note, onDelete: { delete(note) })
                .id(note.persistentModelID)
        } else {
            ContentUnavailableView("No note selected",
                                   systemImage: "note.text",
                                   description: Text("Pick a note, or create one."))
        }
    }

    // MARK: - Actions

    private func newNote() {
        // Don't pile up blank notes if you keep hitting new.
        if let existing = notes.first(where: \.isEmpty) {
            selected = existing
            return
        }
        let note = Note()
        context.insert(note)
        TaskEngine.save(context)
        selected = note
    }

    private func delete(_ note: Note) {
        if selected?.persistentModelID == note.persistentModelID {
            selected = notes.first { $0.persistentModelID != note.persistentModelID }
        }
        context.delete(note)
        TaskEngine.save(context)
    }
}

private struct NoteRow: View {
    let note: Note
    let isSelected: Bool
    @State private var hovering = false

    private var colour: Color { Palette.color(for: note.paletteKey) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if note.isPinned {
                    Image(systemName: "pin.fill").font(.app(8)).foregroundStyle(.orange)
                }
                Text(note.displayTitle)
                    .font(.app(12, .medium))
                    .foregroundStyle(colour)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            if !note.snippet.isEmpty {
                Text(note.snippet)
                    .font(.app(10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            HStack(spacing: 4) {
                Text(Fmt.due(note.updatedAt))
                    .font(.app(9)).foregroundStyle(.tertiary)
                ForEach(note.tags.prefix(2), id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.app(8.5, .medium))
                        .foregroundStyle(Palette.color(for: tag))
                }
            }
        }
        .padding(.leading, Theme.rowInset + 5).padding(.trailing, Theme.rowInset)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(colour.opacity(isSelected ? 0.20 : (hovering ? 0.10 : 0.05)))
        }
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(colour)
                .frame(width: 3)
                .padding(.leading, 4)
                .padding(.vertical, 8)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? colour.opacity(0.5) : .clear, lineWidth: 1)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

private struct NoteEditor: View {
    @Bindable var note: Note
    var onDelete: () -> Void

    @Environment(\.modelContext) private var context

    private var colour: Color { Palette.color(for: note.paletteKey) }

    /// One document. The first line is the title and #hashtags become tags,
    /// so there's no separate field to keep in sync.
    private var text: Binding<String> {
        Binding(
            get: { note.text },
            set: { note.apply(text: $0); TaskEngine.save(context) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(colour).frame(height: 3)

            HStack(spacing: 8) {
                if !note.tags.isEmpty {
                    ForEach(note.tags.prefix(4), id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.app(10, .medium))
                            .foregroundStyle(Palette.color(for: tag))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Palette.color(for: tag).opacity(0.14), in: Capsule())
                    }
                }

                Spacer()

                Button {
                    note.isPinned.toggle()
                    note.touch()
                    TaskEngine.save(context)
                } label: {
                    Image(systemName: note.isPinned ? "pin.fill" : "pin")
                        .foregroundStyle(note.isPinned ? Color.orange : .secondary)
                }
                .buttonStyle(.plain)
                .help(note.isPinned ? "Unpin" : "Pin to the top")

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Delete note")
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 8)

            Divider()

            ZStack(alignment: .topLeading) {
                NoteTextView(text: text, accent: colour)
                    .padding(.horizontal, Theme.gutter)

                if note.text.isEmpty {
                    Text("Title, then your note. Type #tags anywhere.")
                        .font(.app(21, .semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, Theme.gutter)
                        .padding(.top, 10)
                        .allowsHitTesting(false)
                }
            }

            Divider()

            HStack {
                Text("Edited \(note.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.app(10)).foregroundStyle(.tertiary)
                Spacer()
                Text("\(note.text.count) characters")
                    .font(.app(10)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Theme.gutter).padding(.vertical, 8)
        }
    }
}
