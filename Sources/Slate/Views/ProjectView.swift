import SwiftUI

/// The OpenProject section.
///
/// Reads top-down: a bar saying which work package you're looking at, then the
/// structure underneath it on the left, then everything in that structure laid
/// out by status on the right.
struct ProjectView: View {
    @State private var connection = OPConnection.shared
    @State private var store = OPStore.shared
    @State private var expanded: Set<Int> = []
    @State private var selected: OPWorkPackage?
    @State private var detail: DetailTarget?
    @State private var changingRoot = false
    @State private var includeLinked = true
    @AppStorage("op.showStructure") private var showStructure = true

    var body: some View {
        Group {
            if connection.storedKey == nil {
                ConnectView()
            } else if store.rootID == nil && store.root == nil {
                StartHereView { load($0) }
            } else {
                loaded
            }
        }
        .navigationTitle("Project")
        .sheet(item: $detail) { target in
            OPDetailView(id: target.id) { detail = nil }
        }
        .sheet(isPresented: $changingRoot) {
            ChangeRootSheet(current: store.rootID) { id in
                changingRoot = false
                if let id { load(id) }
            }
        }
        .environment(\.openWorkPackage, OpenWorkPackageAction { detail = DetailTarget(id: $0) })
    }

    private func load(_ id: Int) {
        store.rootID = id
        expanded = [id]
        selected = nil
        Task { await store.load() }
    }

    private var loaded: some View {
        VStack(spacing: 0) {
            TopBar(store: store,
                   showStructure: $showStructure,
                   onChange: { changingRoot = true },
                   onRefresh: { Task { await store.load() } })
            Divider()

            if store.isLoading && store.packages.isEmpty {
                LoadingView(status: store.status)
            } else if let error = store.loadError, store.packages.isEmpty {
                FailureView(message: error) { Task { await store.load() } }
            } else {
                HSplitView {
                    if showStructure {
                        structurePane.frame(minWidth: Theme.treePaneMin, idealWidth: 380, maxWidth: 520)
                    }
                    boardPane.frame(minWidth: Theme.detailPaneMin)
                }
            }
        }
        .task {
            if store.packages.isEmpty && !store.isLoading && store.rootID != nil {
                await store.load()
            }
        }
    }

    // MARK: - Structure

    private var structurePane: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeading(title: "Structure",
                        subtitle: "What sits underneath this work package") {
                Button {
                    withAnimation(.snappy(duration: 0.18)) { showStructure = false }
                } label: {
                    Image(systemName: "sidebar.leading")
                        .font(.app(11))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Hide (the board takes the full width)")
            }
            Divider()

            GeometryReader { proxy in
                // Below this the status label and id crowd the subject out, so
                // they step down to a dot and disappear respectively.
                let compact = proxy.size.width < 340
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(store.tree) { node in
                            TreeRow(node: node, depth: 0, compact: compact,
                                    expanded: $expanded, selected: $selected)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .background(.quaternary.opacity(0.22))
    }

    // MARK: - Board

    private var boardPane: some View {
        let focus = selected ?? store.root
        let items = focus.map { store.boardItems(for: $0.id, includeRelated: includeLinked) } ?? []
        // Bugs get their own column rather than being scattered across statuses.
        let bugs = store.bugs(in: items)
        let bugIDs = Set(bugs.map(\.id))
        let work = items.filter { !bugIDs.contains($0.id) }
        let columns = store.statusColumns(for: work)

        return VStack(alignment: .leading, spacing: 0) {
            PaneHeading(title: "Board", subtitle: "Everything in that structure, grouped by status") {
                Toggle(isOn: $includeLinked) {
                    Text("Include linked bugs & items").font(.app(11))
                }
                .toggleStyle(.checkbox)
            }

            scopeBar(focus: focus, count: work.count, bugCount: bugs.count)
            Divider()

            if items.isEmpty {
                ContentUnavailableView("Nothing to show",
                                       systemImage: "tray",
                                       description: Text("This work package has nothing underneath it."))
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(columns, id: \.self) { column in
                            OPBoardColumn(status: column,
                                        packages: work.filter { $0.statusName == column },
                                        selected: $selected)
                        }
                        if !bugs.isEmpty {
                            OPBoardColumn(status: "Bugs", packages: bugs,
                                          selected: $selected, isBugList: true)
                        }
                    }
                    .padding(Theme.gutter - 2)
                }
            }
        }
    }

    @ViewBuilder
    private func scopeBar(focus: OPWorkPackage?, count: Int, bugCount: Int) -> some View {
        if let focus {
            HStack(spacing: 6) {
                Text("Showing").font(.app(11.5)).foregroundStyle(.secondary)
                Text("\(count) item\(count == 1 ? "" : "s")").font(.app(11.5, .semibold))
                if bugCount > 0 {
                    Text("and").font(.app(11.5)).foregroundStyle(.secondary)
                    Text("\(bugCount) bug\(bugCount == 1 ? "" : "s")").font(.app(11.5, .semibold))
                }
                Text("under").font(.app(11.5)).foregroundStyle(.secondary)
                OPTypeBadge(type: focus.typeName)
                Text(focus.subject).font(.app(11.5, .medium)).lineLimit(1)

                Spacer()

                if selected != nil && selected?.id != store.root?.id {
                    Button {
                        selected = nil
                    } label: {
                        Label("Show everything", systemImage: "arrow.up.left")
                            .font(.app(11))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 7)
        }
    }
}

// MARK: - Top bar

private struct TopBar: View {
    let store: OPStore
    @Binding var showStructure: Bool
    var onChange: () -> Void
    var onRefresh: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    if let root = store.root {
                        OPTypeBadge(type: root.typeName)
                        Text(root.subject)
                            .font(.app(15, .semibold))
                            .lineLimit(1)
                    } else {
                        Text("Loading…").font(.app(15, .semibold))
                    }
                }

                if let root = store.root {
                    HStack(spacing: 7) {
                        Text("#\(root.id)")
                            .font(.app(11).monospacedDigit())
                            .foregroundStyle(.secondary)
                        OPStatusPill(status: root.statusName)
                        if let assignee = root.assigneeName {
                            Text("·").foregroundStyle(.tertiary)
                            Text(assignee).font(.app(11)).foregroundStyle(.secondary)
                        }
                        Text("·").foregroundStyle(.tertiary)
                        Text(summary)
                            .font(.app(11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            if store.isLoading { ProgressView().controlSize(.small) }

            Button {
                withAnimation(.snappy(duration: 0.18)) { showStructure.toggle() }
            } label: {
                Label(showStructure ? "Hide structure" : "Show structure",
                      systemImage: showStructure ? "sidebar.leading" : "sidebar.left")
            }
            .labelStyle(.iconOnly)
            .help(showStructure ? "Hide the structure pane" : "Show the structure pane")

            Button(action: onChange) {
                Label("Change work package", systemImage: "arrow.triangle.swap")
                    .font(.app(11.5))
            }

            Button(action: onRefresh) {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .labelStyle(.iconOnly)
            .disabled(store.isLoading)
            .help("Reload from OpenProject")
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 11)
    }

    /// Plain English, not "15 in tree · 390 relations".
    private var summary: String {
        // Counted from the root, so subtrees fetched on demand under linked items don't inflate it.
        let below = store.root.map { store.descendants(of: $0.id, includingSelf: false).count } ?? 0
        let linked = store.relatedPackages.count
        var parts: [String] = []
        parts.append(below == 1 ? "1 item underneath" : "\(below) items underneath")
        if linked > 0 { parts.append(linked == 1 ? "1 linked item" : "\(linked) linked items") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Pane headings

private struct PaneHeading<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    init(title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(12, .semibold))
                Text(subtitle).font(.app(10.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 9)
    }
}

// MARK: - Tree

private struct TreeRow: View {
    let node: OPNode
    let depth: Int
    var compact: Bool = false
    @Binding var expanded: Set<Int>
    @Binding var selected: OPWorkPackage?

    @Environment(\.openWorkPackage) private var openWorkPackage
    @State private var hovering = false

    private var isOpen: Bool { expanded.contains(node.id) }
    private var canExpand: Bool { node.hasChildren || node.hasRelated }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            row
            if isOpen {
                ForEach(node.children) { child in
                    TreeRow(node: child, depth: depth + 1, compact: compact,
                            expanded: $expanded, selected: $selected)
                }
                if node.hasRelated {
                    LinkedGroup(items: node.related, depth: depth + 1,
                                compact: compact, selected: $selected)
                }
            }
        }
    }

    private var row: some View {
        HStack(spacing: 6) {
            Group {
                if canExpand {
                    Button {
                        withAnimation(.snappy(duration: 0.15)) {
                            if isOpen { expanded.remove(node.id) } else { expanded.insert(node.id) }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.app(8, .bold))
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .foregroundStyle(.secondary)
                            .frame(width: 12, height: 12)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Circle().fill(.tertiary).frame(width: 3, height: 3).frame(width: 12)
                }
            }

            OPTypeBadge(type: node.package.typeName)

            Text(node.package.subject)
                .font(.app(12))
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(-1)

            Spacer(minLength: 6)

            if !isOpen && canExpand {
                Text(compact ? compactSummary : childSummary)
                    .font(.app(9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
                    .help(childSummary)
            }

            if compact {
                Circle()
                    .fill(OPTint.forStatus(node.package.statusName))
                    .frame(width: 7, height: 7)
                    .help(node.package.statusName)
            } else {
                OPStatusPill(status: node.package.statusName)

                Text("#\(node.package.id)")
                    .font(.app(9.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .fixedSize()
            }

            InfoButton(visible: hovering) { openWorkPackage(node.package.id) }
        }
        .padding(.leading, CGFloat(depth) * 14 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .background {
            RoundedRectangle(cornerRadius: 6)
                .fill(selected?.id == node.id ? Color.accentColor.opacity(0.18)
                                              : (hovering ? Color.primary.opacity(0.06) : .clear))
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            if canExpand {
                selected = node.package
                withAnimation(.snappy(duration: 0.15)) { _ = expanded.insert(node.id) }
            } else {
                openWorkPackage(node.package.id)
            }
        }
    }

    /// Numbers only, for when the pane is too narrow for words.
    private var compactSummary: String {
        var parts: [String] = []
        if node.hasChildren { parts.append("\(node.children.count)") }
        if node.hasRelated { parts.append("\(node.related.count)↗") }
        return parts.joined(separator: " ")
    }

    /// "3 below" / "21 linked" / "3 below · 21 linked" — never a bare number.
    private var childSummary: String {
        var parts: [String] = []
        if node.hasChildren { parts.append("\(node.children.count) below") }
        if node.hasRelated { parts.append("\(node.related.count) linked") }
        return parts.joined(separator: " · ")
    }
}

/// Non-hierarchical links, collapsed behind one labelled row.
private struct LinkedGroup: View {
    let items: [OPRelatedItem]
    let depth: Int
    var compact: Bool = false
    @Binding var selected: OPWorkPackage?

    @State private var isOpen: Bool?
    @State private var hovering = false

    private var open: Bool { isOpen ?? (items.count <= 40) }

    private var breakdown: [(type: String, count: Int)] {
        Dictionary(grouping: items, by: \.package.typeName)
            .map { (type: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.type < $1.type : $0.count > $1.count }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.app(8, .bold))
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .foregroundStyle(.secondary)
                    .frame(width: 12)

                Image(systemName: "link").font(.app(9)).foregroundStyle(.secondary)

                Text("Linked items").font(.app(11.5, .medium)).foregroundStyle(.secondary)

                Spacer(minLength: 6)

                Text(breakdown.map { "\($0.count) \($0.type.lowercased())\($0.count == 1 ? "" : "s")" }
                        .prefix(2).joined(separator: ", "))
                    .font(.app(9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.leading, CGFloat(depth) * 14 + 4)
            .padding(.trailing, 8)
            .padding(.vertical, 4)
            .background {
                RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.primary.opacity(0.06) : .clear)
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture { withAnimation(.snappy(duration: 0.15)) { isOpen = !open } }

            if open {
                ForEach(items) { item in
                    LinkedRow(item: item, depth: depth + 1, compact: compact, selected: $selected)
                }
            }
        }
    }
}

private struct LinkedRow: View {
    let item: OPRelatedItem
    let depth: Int
    var compact: Bool = false
    @Binding var selected: OPWorkPackage?

    @Environment(\.openWorkPackage) private var openWorkPackage
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "link").font(.app(8)).foregroundStyle(.tertiary).frame(width: 12)

            OPTypeBadge(type: item.package.typeName)

            Text(item.package.subject)
                .font(.app(11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(-1)

            Spacer(minLength: 6)

            if compact {
                Circle()
                    .fill(OPTint.forStatus(item.package.statusName))
                    .frame(width: 6, height: 6)
                    .help(item.package.statusName)
            } else {
                OPStatusPill(status: item.package.statusName)

                Text("#\(item.package.id)")
                    .font(.app(9.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .fixedSize()
            }

            InfoButton(visible: hovering) { openWorkPackage(item.package.id) }
        }
        .padding(.leading, CGFloat(depth) * 14 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 3.5)
        .background {
            RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.primary.opacity(0.06) : .clear)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { openWorkPackage(item.package.id) }
    }
}

// MARK: - Board

private struct OPBoardColumn: View {
    let status: String
    let packages: [OPWorkPackage]
    @Binding var selected: OPWorkPackage?
    /// Not a status: cards show their own status and the task they belong to.
    var isBugList = false

    @Environment(\.openWorkPackage) private var openWorkPackage
    @State private var probing: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(isBugList ? OPTint.forType("Bug") : OPTint.forStatus(status))
                    .frame(width: 8, height: 8)
                Text(status).font(.app(12, .semibold))
                Text("\(packages.count)")
                    .font(.app(10, .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
                Spacer()
            }
            .padding(.horizontal, 4)

            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(packages) { package in
                        OPBoardCard(package: package,
                                    isSelected: selected?.id == package.id,
                                    isLoading: probing == package.id,
                                    showsStatus: isBugList,
                                    context: isBugList ? parentTitle(of: package) : nil)
                            .onTapGesture { drillOrOpen(package) }
                    }
                }
                .padding(.bottom, 30)
            }
            .scrollIndicators(.never)
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(Theme.cardPadding)
        .background(.quaternary.opacity(0.38), in: RoundedRectangle(cornerRadius: 12))
    }

    /// Shows the card's children on the board, fetching them first if the
    /// initial load never reached them; a true leaf opens its details.
    private func drillOrOpen(_ package: OPWorkPackage) {
        let store = OPStore.shared
        if store.hasDrilldown(package.id) {
            selected = package
            return
        }
        guard probing == nil else { return }
        probing = package.id
        Task {
            let hasChildren = await store.loadDrilldown(for: package.id)
            probing = nil
            if hasChildren { selected = package } else { openWorkPackage(package.id) }
        }
    }

    private func parentTitle(of package: OPWorkPackage) -> String? {
        guard let parentID = package.parentID else { return nil }
        return OPStore.shared.package(parentID)?.subject ?? package.links.parent?.title
    }
}

private struct OPBoardCard: View {
    let package: OPWorkPackage
    let isSelected: Bool
    var isLoading = false
    var showsStatus = false
    /// A line under the subject — the parent task, in the bug list.
    var context: String?

    @Environment(\.openWorkPackage) private var openWorkPackage
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                OPTypeBadge(type: package.typeName)
                if showsStatus { OPStatusPill(status: package.statusName) }
                Spacer()
                if isLoading { ProgressView().controlSize(.mini) }
                Text("#\(package.id)")
                    .font(.app(9.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .fixedSize()
                InfoButton(visible: hovering) { openWorkPackage(package.id) }
            }

            Text(package.subject)
                .font(.app(12))
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let context {
                Label(context, systemImage: "arrow.turn.down.right")
                    .font(.app(10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .help(context)
            }

            HStack(spacing: 5) {
                if let assignee = package.assigneeName {
                    chip(assignee, systemImage: "person.fill")
                }
                if let done = package.percentageDone, done > 0 {
                    chip("\(done)% done", systemImage: "chart.pie.fill")
                }
                if let minutes = package.estimatedMinutes, minutes > 0 {
                    chip(Fmt.estimate(minutes), systemImage: "target")
                }
            }
        }
        .padding(Theme.rowInset + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                              lineWidth: isSelected ? 1.5 : 1)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private func chip(_ text: String, systemImage: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage).font(.app(8.5))
            Text(text).lineLimit(1)
        }
        .font(.app(10))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }
}

// MARK: - Entry / change sheets

private struct StartHereView: View {
    var onLoad: (Int) -> Void
    @State private var text = ""

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "point.3.filled.connected.trianglepath.dotted")
                .font(.app(32))
                .foregroundStyle(.tint)

            VStack(spacing: 7) {
                Text("Which work package?")
                    .font(.app(19, .semibold))
                Text("Type the ID of a task in OpenProject — Slate shows everything\nunderneath it: sub-tasks, their bugs, and anything linked to them.")
                    .font(.app(12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            IDField(text: $text, action: { onLoad($0) }, label: "Show it")

            Text("You'll find the ID in the OpenProject URL, e.g. /work_packages/10880")
                .font(.app(10.5))
                .foregroundStyle(.tertiary)
        }
        .padding(Theme.gutter + 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ChangeRootSheet: View {
    let current: Int?
    var onDone: (Int?) -> Void
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Change work package").font(.app(15, .semibold))
                Text("Slate will show everything underneath the ID you enter.")
                    .font(.app(12)).foregroundStyle(.secondary)
            }

            IDField(text: $text, action: { onDone($0) }, label: "Show it")

            HStack {
                Spacer()
                Button("Cancel") { onDone(nil) }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(Theme.gutter + 4)
        .frame(width: 420)
        .onAppear { if let current { text = "\(current)" } }
    }
}

/// Shared "#____ [button]" control so entry looks the same everywhere.
private struct IDField: View {
    @Binding var text: String
    var action: (Int) -> Void
    var label: String

    @FocusState private var focused: Bool

    private var parsed: Int? {
        Int(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: ""))
    }

    var body: some View {
        HStack(spacing: 9) {
            Text("#").font(.app(16, .semibold)).foregroundStyle(.tertiary)
            TextField("10880", text: $text)
                .textFieldStyle(.plain)
                .font(.app(16, .medium).monospacedDigit())
                .frame(width: 110, height: 22)
                .focused($focused)
                .onSubmit { if let parsed { action(parsed) } }
            Button(label) { if let parsed { action(parsed) } }
                .buttonStyle(.borderedProminent)
                .disabled(parsed == nil)
        }
        .padding(.horizontal, Theme.gutter).padding(.vertical, 10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary, lineWidth: 1) }
        .onAppear { focused = true }
    }
}

// MARK: - States

private struct LoadingView: View {
    let status: String?

    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text(status ?? "Loading from OpenProject…")
                .font(.app(12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FailureView: View {
    let message: String
    var retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle").font(.app(24)).foregroundStyle(.orange)
            Text(message)
                .font(.app(12.5)).multilineTextAlignment(.center)
                .foregroundStyle(.secondary).textSelection(.enabled)
            Button("Try again", action: retry)
        }
        .padding(Theme.gutter + 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Shared labels

/// Always-available way into the details, regardless of what a tap does.
struct InfoButton: View {
    var visible: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "info.circle")
                .font(.app(11))
                .foregroundStyle(visible ? .secondary : .tertiary)
                .contentShape(Rectangle())
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
        .help("Show details")
    }
}

/// The work package type, spelled out. It used to abbreviate — which turned
/// "Optimization" into OPTI and "DB Change Request" into DCR.
struct OPTypeBadge: View {
    let type: String

    var body: some View {
        Text(type)
            .font(.app(9.5, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(OPTint.forType(type), in: RoundedRectangle(cornerRadius: 4))
    }
}

/// The status, spelled out. A bare coloured dot told you nothing without hovering.
struct OPStatusPill: View {
    let status: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(OPTint.forStatus(status)).frame(width: 5, height: 5)
            Text(status)
                .font(.app(9.5, .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(OPTint.forStatus(status).opacity(0.14), in: Capsule())
    }
}

enum OPTint {
    /// Instances rename and add types freely, so match loosely and fall back to
    /// a colour derived from the name rather than showing everything grey.
    static func forType(_ type: String) -> Color {
        switch type.lowercased() {
        case let t where t.contains("bug"):       return .red
        case let t where t.contains("epic"):      return .purple
        case let t where t.contains("feature"):   return .indigo
        case let t where t.contains("story"):     return .teal
        case let t where t.contains("task"):      return .blue
        case let t where t.contains("milestone"): return .orange
        case let t where t.contains("phase"):     return .brown
        default: return stable(type)
        }
    }

    static func forStatus(_ status: String) -> Color {
        switch status.lowercased() {
        case let s where s.contains("new"):      return .gray
        case let s where s.contains("progress"): return .orange
        case let s where s.contains("develop"):  return .orange
        case let s where s.contains("test"):     return .yellow
        case let s where s.contains("review"):   return .purple
        case let s where s.contains("closed"),
             let s where s.contains("done"),
             let s where s.contains("verified"),
             let s where s.contains("resolve"):  return .green
        case let s where s.contains("reject"):   return .red
        case let s where s.contains("hold"),
             let s where s.contains("block"):    return .red
        default: return stable(status)
        }
    }

    /// Deterministic across launches — `hashValue` is seeded per process.
    private static func stable(_ text: String) -> Color {
        var hash: UInt64 = 5381
        for byte in text.utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        return Color(hue: Double(hash % 360) / 360, saturation: 0.5, brightness: 0.72)
    }
}
