import Foundation
import SwiftData

@MainActor
enum DataController {
    static let container: ModelContainer = {
        // Slate is notes + calendar now, but the task models stay in the schema:
        // dropping an entity once made lightweight migration wipe every row,
        // notes included. Unused, they cost nothing and keep old data readable.
        let schema = Schema([TaskItem.self, Subtask.self, Person.self, Sprint.self, Note.self])
        let folder = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Slate", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let storeURL = folder.appendingPathComponent("Slate.store")

        // Snapshot before opening. SwiftData's lightweight migration can rewrite
        // the store in place and silently drop every row — removing the
        // WorkSession entity did exactly that, and there was nothing to restore
        // from. A 70 KB copy per launch is a cheap insurance policy.
        backup(storeURL)

        let config = ModelConfiguration(schema: schema, url: storeURL)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // An incompatible store (an old schema, say) used to silently fall
            // back to memory, which looks exactly like "my tasks vanished".
            // Move it aside instead, so the data is still on disk to recover.
            let url = config.url
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let backup = url.deletingLastPathComponent().appendingPathComponent("Slate-\(stamp).store.backup")
            try? FileManager.default.moveItem(at: url, to: backup)
            NSLog("Slate: could not open store (\(error)). Moved it to \(backup.lastPathComponent).")
            return try! ModelContainer(for: schema, configurations: [config])
        }
    }()

    static var context: ModelContext { container.mainContext }

    static var backupsFolder: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Slate/Backups", isDirectory: true)
    }

    /// Keeps the seven most recent snapshots.
    private static func backup(_ storeURL: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storeURL.path) else { return }

        let folder = backupsFolder
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmmss"
        let name = "Slate-\(stamp.string(from: Date()))"

        // Copy the sidecars too — a store without its -wal can be a stale snapshot.
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: storeURL.path + suffix)
            guard fm.fileExists(atPath: source.path) else { continue }
            try? fm.copyItem(at: source, to: folder.appendingPathComponent("\(name).store\(suffix)"))
        }

        let existing = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let stores = existing.filter { $0.lastPathComponent.hasSuffix(".store") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in stores.dropFirst(7) {
            for suffix in ["", "-wal", "-shm"] {
                try? fm.removeItem(at: URL(fileURLWithPath: old.path + suffix))
            }
        }
    }
}
