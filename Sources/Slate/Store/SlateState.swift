import SwiftUI
import SwiftData

/// Split: the notes list beside the editor. Sidebar: folders get their own
/// column on the left.
enum PaneLayout: String, CaseIterable, Identifiable {
    case split, sidebar
    var id: String { rawValue }
    var title: String {
        switch self {
        case .split:   return "Notes + Editor"
        case .sidebar: return "Folder Sidebar"
        }
    }
}

/// What the window is showing: which folder, which note, whether search is up.
@Observable
@MainActor
final class SlateState {
    static let shared = SlateState()
    private init() {}

    var folder = "all"
    /// The folder dropdown above the notes list.
    var folderOpen = false
    /// Built-in folders, then the ones you've made. "all" is a view, not a place.
    private(set) var folders = SlateState.builtInFolders + SlateState.savedFolders()
    var note: Note?
    /// Narrow windows show one pane at a time: the editor replaces the list.
    var editorOpen = false
    /// ⌘K: asks the list's search field to take focus.
    var focusSearch = false
    var search = ""
    private(set) var toast: String?
    private var toastTask: Task<Void, Never>?

    private var context: ModelContext { DataController.context }

    func flash(_ message: String) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { toast = message }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            if !Task.isCancelled { withAnimation(.easeIn(duration: 0.2)) { toast = nil } }
        }
    }

    // MARK: - Folders

    static let builtInFolders: [(id: String, name: String)] = [("all", "All notes"), ("meetings", "Meetings"), ("personal", "Personal")]

    /// Folders you've made, kept as `[id, name]` pairs.
    private static func savedFolders() -> [(id: String, name: String)] {
        (UserDefaults.standard.array(forKey: "folders") as? [[String]] ?? []).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }

    /// A note in a folder that no longer exists still shows under All notes.
    func folderName(_ id: String) -> String { folders.first { $0.id == id }?.name ?? "Notes" }

    /// "New folder", then "New folder 2", "New folder 3"… — never a duplicate.
    nonisolated static func nextFolderName(after names: [String]) -> String {
        var n = 1
        func name(_ k: Int) -> String { k > 1 ? "New folder \(k)" : "New folder" }
        while names.contains(name(n)) { n += 1 }
        return name(n)
    }

    func addFolder() {
        let made = (id: "f\(Int(Date().timeIntervalSince1970 * 1000))", name: Self.nextFolderName(after: folders.map(\.name)))
        folders.append(made)
        UserDefaults.standard.set(folders.dropFirst(Self.builtInFolders.count).map { [$0.id, $0.name] }, forKey: "folders")
        folder = made.id
        folderOpen = false
        flash("Folder created")
    }

    // MARK: - Notes

    func select(_ n: Note) {
        BodyEditor.Coordinator.active?.save()
        withAnimation(.snappy(duration: 0.28)) {
            // Like Apple Notes, a note you leave without writing anything isn't kept.
            if let old = note, old !== n, !old.isDeleted, old.isEmpty { context.delete(old) }
            note = n
            editorOpen = true
        }
    }

    func newNote() {
        let n = Note()
        n.folder = folder == "all" ? "personal" : folder
        context.insert(n)
        select(n)
    }

    /// `next` opens in its place if `n` is the open note.
    func delete(_ n: Note, next: Note?) {
        BodyEditor.Coordinator.active?.save()
        withAnimation(.snappy(duration: 0.28)) {
            if n === note {
                note = next
                editorOpen = false
            }
            context.delete(n)
        }
        flash("Note deleted")
    }
}
