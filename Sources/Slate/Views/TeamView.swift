import SwiftUI
import SwiftData

/// Who's on the team, and what each of them is carrying.
struct TeamView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query(sort: \Person.name) private var people: [Person]
    @Query private var tasks: [TaskItem]

    @State private var newName = ""
    @State private var editing: Person?

    private var unassigned: [TaskItem] {
        tasks.filter { $0.assignee == nil && !$0.isDone }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                addRow

                if people.isEmpty {
                    ContentUnavailableView("No one yet",
                                           systemImage: "person.2",
                                           description: Text("Add a teammate above, or type +name when capturing a task."))
                        .frame(height: 220)
                } else {
                    VStack(spacing: 8) {
                        ForEach(people) { person in
                            PersonCard(person: person, onDelete: { delete(person) })
                        }
                    }
                }

                if !unassigned.isEmpty {
                    unassignedSection
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, Theme.gutter + 4)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Team")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Team").font(.app(22, .semibold))
            Text("Assign tasks to people. Everything stays local to your Mac.")
                .font(.app(12)).foregroundStyle(.secondary)
        }
    }

    private var addRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "person.badge.plus").foregroundStyle(.secondary)
            TextField("Add a teammate — name, or \"Name, Role\"", text: $newName)
                .textFieldStyle(.plain)
                .font(.app(13))
                .onSubmit(add)
            Button("Add", action: add)
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, Theme.rowInset + 4).padding(.vertical, 9)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
    }

    private var unassignedSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.app(11)).foregroundStyle(.secondary)
                Text("Unassigned").font(.app(12, .semibold))
                Text("\(unassigned.count)")
                    .font(.app(10, .medium))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
            }
            ForEach(unassigned.prefix(8)) { task in
                TaskRowView(task: task, showStatus: true)
            }
        }
        .padding(.top, 4)
    }

    private func add() {
        let raw = newName.trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty else { return }
        let parts = raw.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let person = Person(name: parts[0], role: parts.count > 1 ? parts[1] : "")
        context.insert(person)
        TaskEngine.save(context)
        newName = ""
    }

    private func delete(_ person: Person) {
        // Tasks survive; the relationship nullifies so they land in Unassigned.
        context.delete(person)
        TaskEngine.save(context)
    }
}

private struct PersonCard: View {
    @Bindable var person: Person
    var onDelete: () -> Void

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @State private var expanded = false

    private var colour: Color { Palette.color(for: person.name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Avatar(person: person, size: 34)

                VStack(alignment: .leading, spacing: 2) {
                    TextField("Name", text: $person.name)
                        .textFieldStyle(.plain)
                        .font(.app(13, .medium))
                    TextField("Role", text: $person.role)
                        .textFieldStyle(.plain)
                        .font(.app(11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(person.openTaskCount) open")
                        .font(.app(11, .medium))
                    Text("\(person.tasks.count - person.openTaskCount) done")
                        .font(.app(10)).foregroundStyle(.secondary)
                }

                Button {
                    withAnimation(.snappy(duration: 0.15)) { expanded.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.app(9, .bold))
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(person.tasks.isEmpty)

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.app(10))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove — their tasks become unassigned")
            }
            .padding(Theme.rowInset + 3)

            if expanded && !person.tasks.isEmpty {
                Divider()
                VStack(spacing: 1) {
                    ForEach(person.tasks.filter { !$0.isDone }.sorted { $0.priority.rawValue > $1.priority.rawValue }) { task in
                        TaskRowView(task: task, showStatus: true)
                    }
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 5)
            }
        }
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(colour).frame(width: 3).padding(.vertical, 8)
        }
        .onChange(of: person.name) { _, _ in TaskEngine.save(context) }
        .onChange(of: person.role) { _, _ in TaskEngine.save(context) }
    }
}

/// Initials on a colour derived from the name, so the same person is always
/// the same colour without anyone choosing one.
struct Avatar: View {
    let person: Person
    var size: CGFloat = 22

    var body: some View {
        Text(person.initials)
            .font(.app(size * 0.4, .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Palette.color(for: person.name), in: Circle())
    }
}
