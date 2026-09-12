import Foundation
import SwiftData

/// Builds the "yesterday / today / blockers" note from what you actually
/// finished and planned, so standup doesn't depend on remembering.
@MainActor
enum StandupBuilder {

    struct Report {
        var previousDay: Date
        var previous: [Line]
        var today: [Line]
        var blockers: [Line]

        struct Line {
            var title: String
            var detail: String
        }
    }

    /// The most recent day before `day` on which anything was completed.
    static func lastActiveDay(before day: Date, tasks: [TaskItem]) -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let completions = tasks.compactMap { task -> Date? in
            guard let done = task.completedAt else { return nil }
            let dayStart = cal.startOfDay(for: done)
            return dayStart < start ? dayStart : nil
        }
        return completions.max() ?? cal.date(byAdding: .day, value: -1, to: start)!
    }

    static func report(for day: Date = Date(), tasks: [TaskItem]) -> Report {
        let cal = Calendar.current
        let previousDay = lastActiveDay(before: day, tasks: tasks)

        func completed(on target: Date) -> [Report.Line] {
            tasks
                .filter { $0.completedAt.map { cal.isDate($0, inSameDayAs: target) } ?? false }
                .sorted { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
                .map { Report.Line(title: $0.title, detail: "done") }
        }

        let plan = tasks
            .filter { $0.status == .inProgress || ($0.status == .today && !$0.isDone) }
            .sorted { lhs, rhs in
                if lhs.status != rhs.status { return lhs.status == .inProgress }
                if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
                return lhs.sortIndex < rhs.sortIndex
            }
            .map { Report.Line(title: $0.title, detail: $0.status == .inProgress ? "in progress" : "") }

        let blockers = tasks
            .filter { $0.status == .blocked }
            .map { Report.Line(title: $0.title, detail: $0.blockedReason) }

        return Report(previousDay: previousDay,
                      previous: completed(on: previousDay),
                      today: plan,
                      blockers: blockers)
    }

    static func plainText(_ report: Report) -> String {
        func section(_ heading: String, _ lines: [Report.Line], empty: String) -> String {
            guard !lines.isEmpty else { return "\(heading)\n• \(empty)" }
            let body = lines.map { line in
                line.detail.isEmpty ? "• \(line.title)" : "• \(line.title) (\(line.detail))"
            }.joined(separator: "\n")
            return "\(heading)\n\(body)"
        }

        let cal = Calendar.current
        let yesterdayLabel = cal.isDateInYesterday(report.previousDay)
            ? "Yesterday"
            : Fmt.shortDay(report.previousDay)

        return [
            section("\(yesterdayLabel):", report.previous, empty: "Nothing completed"),
            section("Today:", report.today, empty: "Planning"),
            section("Blockers:", report.blockers, empty: "None")
        ].joined(separator: "\n\n")
    }
}
