import SwiftUI
import SwiftData

/// The ⌃⌥Space bar: one line in, one task out, back to work.
struct QuickCaptureView: View {
    var onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @State private var text = ""
    @FocusState private var focused: Bool

    private var draft: TaskDraft { QuickParse.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "bolt.circle.fill")
                    .font(.app(20))
                    .foregroundStyle(.tint)
                TextField("What needs doing?", text: $text)
                    .textFieldStyle(.plain)
                    .font(.app(17))
                    .frame(height: 24)
                    .focused($focused)
                    .onSubmit(save)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 14)

            Divider()

            HStack(spacing: 6) {
                if draft.isEmpty {
                    hint("#tag")
                    hint("!p1")
                    hint(">today")
                    hint("@tomorrow")
                    hint("~45m")
                } else {
                    chip(draft.status.title, systemImage: draft.status.symbol, tint: draft.status.tint)
                    if draft.priority != .none {
                        chip(draft.priority.title, systemImage: "flag.fill", tint: draft.priority.tint)
                    }
                    if let due = draft.dueDate {
                        chip(Fmt.due(due), systemImage: "calendar", tint: .blue)
                    }
                    if draft.estimateMinutes > 0 {
                        chip(Fmt.estimate(draft.estimateMinutes), systemImage: "target", tint: .teal)
                    }
                    ForEach(draft.tags, id: \.self) { tag in
                        chip(tag, systemImage: "number", tint: .purple)
                    }
                }
                Spacer()
                Text("⏎ save   esc close")
                    .font(.app(10))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 10)
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .onAppear { focused = true; text = "" }
        .onExitCommand { onFinish() }
    }

    private func save() {
        guard !draft.isEmpty else { onFinish(); return }
        TaskEngine.create(draft, in: context)
        text = ""
        onFinish()
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
    }

    private func chip(_ text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage)
            Text(text)
        }
        .font(.app(10.5, .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 6).padding(.vertical, 2.5)
        .background(tint.opacity(0.14), in: Capsule())
    }
}
