import SwiftUI
import AppKit

/// Full detail for one work package, with an inline status change.
///
/// Re-fetches on open rather than trusting the list payload: descriptions can be
/// trimmed in collection responses, and the write below needs a fresh
/// `lockVersion` or OpenProject rejects it.
struct OPDetailView: View {
    let id: Int
    var onClose: () -> Void

    @State private var package: OPWorkPackage?
    @State private var statuses: [OPStatus] = []
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var error: String?
    @State private var store = OPStore.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if isLoading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let package {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        title(package)
                        if let error { errorBanner(error) }
                        statusRow(package)
                        fields(package)
                        parentRow(package)
                        relationsRow(package)
                        description(package)
                    }
                    .padding(Theme.gutter + 4)
                    .frame(maxWidth: 620, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ContentUnavailableView("Couldn't load #\(id)",
                                       systemImage: "exclamationmark.triangle",
                                       description: Text(error ?? "Unknown error"))
            }
        }
        .frame(width: 640, height: 620)
        .task { await load() }
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            Text("Work package").font(.app(12, .semibold)).foregroundStyle(.secondary)
            Spacer()
            if let url = openProjectURL {
                Link(destination: url) {
                    Label("Open in OpenProject", systemImage: "arrow.up.right.square")
                        .font(.app(11.5))
                }
            }
            Button("Done", action: onClose).keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 11)
    }

    private func title(_ package: OPWorkPackage) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                OPTypeBadge(type: package.typeName)
                Text("#\(package.id)")
                    .font(.app(11).monospacedDigit())
                    .foregroundStyle(.tertiary)
                Spacer()
            }
            Text(package.subject)
                .font(.app(18, .semibold))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func statusRow(_ package: OPWorkPackage) -> some View {
        HStack(spacing: 9) {
            if statuses.isEmpty {
                OPStatusPill(status: package.statusName)
            } else {
                Circle().fill(OPTint.forStatus(package.statusName)).frame(width: 9, height: 9)
                Picker("", selection: Binding(
                    get: { package.statusID ?? -1 },
                    set: { newValue in Task { await change(to: newValue) } }
                )) {
                    ForEach(statuses) { status in
                        Text(status.name).tag(status.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 220)
                .disabled(isSaving)
            }

            if isSaving { ProgressView().controlSize(.small) }
            Spacer()
        }
    }

    private func fields(_ package: OPWorkPackage) -> some View {
        FlowLayout(spacing: 8) {
            if let assignee = package.assigneeName { field("Assignee", assignee, "person.fill") }
            if let priority = package.priorityName { field("Priority", priority, "flag.fill") }
            if let done = package.percentageDone { field("% Complete", "\(done)%", "chart.pie.fill") }
            if let minutes = package.estimatedMinutes, minutes > 0 {
                field("Estimate", Fmt.estimate(minutes), "target")
            }
            if let start = package.startDate { field("Start", start, "calendar") }
            if let due = package.dueDate { field("Finish", due, "calendar.badge.clock") }
        }
    }

    private func field(_ label: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.app(9)).foregroundStyle(.secondary)
            Text(label).font(.app(10)).foregroundStyle(.secondary)
            Text(value).font(.app(11, .medium))
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
    }

    @ViewBuilder
    private func parentRow(_ package: OPWorkPackage) -> some View {
        if let parentID = package.parentID {
            VStack(alignment: .leading, spacing: 5) {
                sectionLabel("Parent")
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.left.up").font(.app(9)).foregroundStyle(.secondary)
                    if let parent = store.package(parentID) {
                        OPTypeBadge(type: parent.typeName)
                        Text(parent.subject).font(.app(12))
                    } else {
                        Text(package.links.parent?.title ?? "#\(parentID)").font(.app(12))
                    }
                    Text("#\(parentID)").font(.app(10).monospacedDigit()).foregroundStyle(.tertiary)
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private func relationsRow(_ package: OPWorkPackage) -> some View {
        let related = store.relatedLinks(for: package.id)
        if !related.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                sectionLabel("Relations (\(related.count))")
                VStack(spacing: 2) {
                    ForEach(related.prefix(12)) { item in
                        HStack(spacing: 6) {
                            Text(item.label)
                                .font(.app(8.5, .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 3))
                            OPTypeBadge(type: item.package.typeName)
                            Text(item.package.subject).font(.app(11.5)).lineLimit(1)
                            Spacer()
                            Text("#\(item.package.id)")
                                .font(.app(9.5).monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }
                    if related.count > 12 {
                        Text("+ \(related.count - 12) more")
                            .font(.app(10.5)).foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func description(_ package: OPWorkPackage) -> some View {
        let raw = package.description?.raw ?? ""
        VStack(alignment: .leading, spacing: 5) {
            sectionLabel("Description")
            if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("No description.").font(.app(12)).foregroundStyle(.tertiary)
            } else {
                Text(RichText.attributed(raw))
                    .font(.app(12))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.rowInset + 3)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.app(9.5, .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.5)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.app(11.5)).textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
    }

    private var openProjectURL: URL? {
        OPConnection.shared.normalisedURL?.appendingPathComponent("work_packages/\(id)")
    }

    // MARK: - Data

    private func load() async {
        guard let client = OPConnection.shared.client else {
            error = "Not connected."
            isLoading = false
            return
        }
        do {
            package = try await client.workPackage(id: id)
            statuses = (try? await client.allowedStatuses(workPackageID: id)) ?? []
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    private func change(to statusID: Int) async {
        guard let client = OPConnection.shared.client,
              let current = package,
              statusID != current.statusID else { return }

        isSaving = true
        error = nil
        do {
            package = try await client.updateStatus(workPackageID: current.id,
                                                    statusID: statusID,
                                                    lockVersion: current.lockVersion)
            await store.refresh(current.id)
        } catch {
            self.error = error.localizedDescription
            // Put the picker back where the server says it is.
            package = try? await client.workPackage(id: current.id)
        }
        isSaving = false
    }
}

/// Sheet target — a bare Int isn't Identifiable.
struct DetailTarget: Identifiable, Hashable {
    var id: Int
}

/// Lets any row deep in the tree open a detail sheet owned by ProjectView.
struct OpenWorkPackageAction {
    var handler: (Int) -> Void
    func callAsFunction(_ id: Int) { handler(id) }
}

private struct OpenWorkPackageKey: EnvironmentKey {
    static let defaultValue = OpenWorkPackageAction { _ in }
}

extension EnvironmentValues {
    var openWorkPackage: OpenWorkPackageAction {
        get { self[OpenWorkPackageKey.self] }
        set { self[OpenWorkPackageKey.self] = newValue }
    }
}
