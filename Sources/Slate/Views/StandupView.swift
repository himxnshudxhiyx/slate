import SwiftUI
import SwiftData
import AppKit

struct StandupView: View {
    @Query private var tasks: [TaskItem]
    @State private var copied = false

    private var report: StandupBuilder.Report {
        StandupBuilder.report(tasks: tasks)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Standup")
                            .font(.app(22, .semibold))
                        Text("Built from what you actually tracked.")
                            .font(.app(12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(StandupBuilder.plainText(report), forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.borderedProminent)
                }

                section(heading(for: report.previousDay), lines: report.previous,
                        empty: "No tracked work", tint: .secondary)
                section("Today", lines: report.today, empty: "Nothing planned", tint: .blue)
                section("Blockers", lines: report.blockers, empty: "None", tint: .red)

                VStack(alignment: .leading, spacing: 6) {
                    Text("PREVIEW")
                        .font(.app(9.5, .semibold))
                        .foregroundStyle(.secondary)
                        .tracking(0.5)
                    Text(StandupBuilder.plainText(report))
                        .font(.system(size: 11.5, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.rowInset + 4)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, Theme.gutter + 4)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Standup")
    }

    private func heading(for day: Date) -> String {
        Calendar.current.isDateInYesterday(day) ? "Yesterday" : Fmt.shortDay(day)
    }

    private func section(_ title: String, lines: [StandupBuilder.Report.Line], empty: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.app(12, .semibold))
                .foregroundStyle(tint)
            if lines.isEmpty {
                Text(empty).font(.app(12)).foregroundStyle(.tertiary)
            } else {
                ForEach(lines.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Circle().fill(tint.opacity(0.5)).frame(width: 4, height: 4)
                        Text(lines[i].title).font(.app(12.5))
                        if !lines[i].detail.isEmpty {
                            Text(lines[i].detail)
                                .font(.app(10.5))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                        }
                        Spacer()
                    }
                }
            }
        }
    }
}
