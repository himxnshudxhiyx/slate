import Foundation
import Observation

/// Loads one work package and everything hanging off it.
///
/// You give it a single id — say 10880 — and it walks *down* the hierarchy
/// (children, their subtasks, their bugs, as deep as it goes) and also pulls the
/// non-hierarchical relations on every node it finds. Nothing here is scoped to
/// a project: a child or a related bug filed in another project comes along too.
@Observable
@MainActor
final class OPStore {
    static let shared = OPStore()

    private(set) var root: OPWorkPackage?
    private(set) var packages: [OPWorkPackage] = []
    private(set) var relations: [OPRelation] = []
    /// Work packages reached only through a relation, not the hierarchy.
    private(set) var relatedPackages: [OPWorkPackage] = []

    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var lastSync: Date?
    private(set) var status: String?

    /// The work package the whole tree hangs from.
    var rootID: Int? {
        didSet {
            UserDefaults.standard.set(rootID ?? 0, forKey: Keys.rootID)
            if rootID != oldValue { clear() }
        }
    }

    private enum Keys { static let rootID = "op.rootID" }
    private let maxDepth = 12

    private init() {
        let stored = UserDefaults.standard.integer(forKey: Keys.rootID)
        rootID = stored > 0 ? stored : nil
    }

    private func clear() {
        root = nil
        packages = []
        relations = []
        relatedPackages = []
        lastSync = nil
        loadError = nil
    }

    // MARK: - Loading

    func load() async {
        guard let client = OPConnection.shared.client else {
            loadError = "Not connected to OpenProject."
            return
        }
        guard let rootID else {
            loadError = "Enter a work package ID to load."
            return
        }

        isLoading = true
        loadError = nil
        defer { isLoading = false; status = nil }

        do {
            status = "Fetching #\(rootID)…"
            let rootPackage = try await client.workPackage(id: rootID)

            // Walk down a level at a time — one request per level, not per node.
            var collected = [rootPackage]
            var seen: Set<Int> = [rootPackage.id]
            var frontier = [rootPackage.id]
            var depth = 0

            while !frontier.isEmpty && depth < maxDepth {
                status = "Loading level \(depth + 1) (\(collected.count) so far)…"
                let children = try await client.children(ofAny: frontier)
                let fresh = children.filter { seen.insert($0.id).inserted }
                if fresh.isEmpty { break }
                collected.append(contentsOf: fresh)
                frontier = fresh.map(\.id)
                depth += 1
            }

            // Then the relations on everything we found, batched.
            status = "Loading relations…"
            let found = try await client.relations(involving: collected.map(\.id))

            // Anything on the far end of a relation that isn't already in the tree.
            let counterparts = Set(found.compactMap { relation -> Int? in
                guard let from = relation.fromID, let to = relation.toID else { return nil }
                return seen.contains(from) ? to : from
            }).subtracting(seen)

            var outside: [OPWorkPackage] = []
            if !counterparts.isEmpty {
                status = "Loading \(counterparts.count) related item\(counterparts.count == 1 ? "" : "s")…"
                outside = (try? await client.workPackages(ids: Array(counterparts))) ?? []
            }

            root = rootPackage
            packages = collected
            relations = found
            relatedPackages = outside
            lastSync = Date()
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// Re-reads a single node after a write, so `lockVersion` and status stay honest.
    func refresh(_ id: Int) async {
        guard let client = OPConnection.shared.client else { return }
        guard let updated = try? await client.workPackage(id: id) else { return }
        if let index = packages.firstIndex(where: { $0.id == id }) {
            packages[index] = updated
        }
        if root?.id == id { root = updated }
    }

    // MARK: - Hierarchy

    var byID: [Int: OPWorkPackage] {
        Dictionary((packages + relatedPackages).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func package(_ id: Int) -> OPWorkPackage? { byID[id] }

    private var childrenByParent: [Int: [OPWorkPackage]] {
        var result: [Int: [OPWorkPackage]] = [:]
        for package in packages {
            guard let parent = package.parentID else { continue }
            result[parent, default: []].append(package)
        }
        for key in result.keys {
            // Stable ordering so nothing jumps around between refreshes.
            result[key]?.sort { lhs, rhs in
                lhs.typeName == rhs.typeName ? lhs.id < rhs.id : lhs.typeName < rhs.typeName
            }
        }
        return result
    }

    var tree: [OPNode] {
        guard let root else { return [] }
        return [node(for: root, children: childrenByParent, depth: 0)]
    }

    private func node(for package: OPWorkPackage, children: [Int: [OPWorkPackage]], depth: Int) -> OPNode {
        let kids = depth >= maxDepth ? [] : (children[package.id] ?? []).map {
            node(for: $0, children: children, depth: depth + 1)
        }
        return OPNode(package: package, children: kids, related: relatedLinks(for: package.id))
    }

    /// Relations on a node, resolved to the work package on the other end.
    func relatedLinks(for id: Int) -> [OPRelatedItem] {
        relations.compactMap { relation in
            guard relation.fromID == id || relation.toID == id,
                  let otherID = relation.counterpart(of: id),
                  let other = byID[otherID] else { return nil }
            return OPRelatedItem(relationID: relation.id,
                                 label: relation.label(from: id),
                                 package: other)
        }
        .sorted { $0.package.id < $1.package.id }
    }

    /// Everything below `id`, flattened — what the status board shows.
    func descendants(of id: Int, includingSelf: Bool = true) -> [OPWorkPackage] {
        let children = childrenByParent
        guard let start = byID[id] else { return [] }

        var result: [OPWorkPackage] = includingSelf ? [start] : []
        var queue = children[id] ?? []
        var seen: Set<Int> = [id]

        while !queue.isEmpty {
            let next = queue.removeFirst()
            guard seen.insert(next.id).inserted else { continue }
            result.append(next)
            queue.append(contentsOf: children[next.id] ?? [])
        }
        return result
    }

    /// What the board shows for a node: its subtree, plus — since bugs hang off
    /// work here by relation rather than by parent — the related items of every
    /// node in that subtree.
    func boardItems(for id: Int, includeRelated: Bool) -> [OPWorkPackage] {
        let subtree = descendants(of: id)
        guard includeRelated else { return subtree }

        var seen = Set(subtree.map(\.id))
        var result = subtree
        for package in subtree {
            for item in relatedLinks(for: package.id) where seen.insert(item.package.id).inserted {
                result.append(item.package)
            }
        }
        return result
    }

    /// Is there anything *below* this node worth drilling into?
    ///
    /// Children always count. Relations are trickier: relations are symmetric,
    /// so a bug hanging off Vouchers reports one relation — pointing straight
    /// back at Vouchers. Treating that as a drilldown sent you to a board of
    /// "this bug plus the task you just came from", which is useless. A single
    /// relation therefore means leaf (open its details); a module like Vouchers
    /// with 21 of them still drills down.
    func hasDrilldown(_ id: Int) -> Bool {
        if packages.contains(where: { $0.parentID == id }) { return true }
        return relatedLinks(for: id).count > 1
    }

    func ancestors(of id: Int) -> [OPWorkPackage] {
        var chain: [OPWorkPackage] = []
        var current = byID[id]?.parentID
        var guardCount = 0
        while let parentID = current, let parent = byID[parentID], guardCount < maxDepth {
            chain.insert(parent, at: 0)
            current = parent.parentID
            guardCount += 1
        }
        return chain
    }

    func statusColumns(for packages: [OPWorkPackage]) -> [String] {
        var seen: [String] = []
        for package in packages where !seen.contains(package.statusName) {
            seen.append(package.statusName)
        }
        return seen
    }

    /// Counts for the header: how many of each type came back.
    var typeBreakdown: [(type: String, count: Int)] {
        Dictionary(grouping: packages, by: \.typeName)
            .map { (type: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.type < $1.type : $0.count > $1.count }
    }
}

struct OPNode: Identifiable, Hashable {
    var package: OPWorkPackage
    var children: [OPNode]
    var related: [OPRelatedItem]

    var id: Int { package.id }
    var hasChildren: Bool { !children.isEmpty }
    var hasRelated: Bool { !related.isEmpty }
}

struct OPRelatedItem: Identifiable, Hashable {
    var relationID: Int
    var label: String
    var package: OPWorkPackage

    var id: Int { relationID }
}
