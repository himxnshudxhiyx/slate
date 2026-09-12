import SwiftUI
import SwiftData

/// Month grid of your own tasks, placed on their due dates.
///
/// Only Slate tasks — OpenProject work packages are read from someone else's
/// schedule and don't belong here.
struct CalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var app
    @Query private var tasks: [TaskItem]

    @State private var month = Calendar.current.startOfMonth(for: Date())
    @State private var showCompleted = false
    @State private var composingDay: Date?
    @State private var draftTitle = ""

    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            weekdayStrip
            grid
            Divider()
            unscheduledStrip
        }
        .navigationTitle("Calendar")
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Text(monthTitle)
                .font(.app(17, .semibold))
                .frame(minWidth: 170, alignment: .leading)

            HStack(spacing: 2) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                Button("Today") { month = cal.startOfMonth(for: Date()) }
                    .font(.app(11.5))
                Button { step(1) } label: { Image(systemName: "chevron.right") }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Text(scheduledSummary)
                .font(.app(11.5))
                .foregroundStyle(.secondary)

            Toggle(isOn: $showCompleted) {
                Text("Show completed").font(.app(11))
            }
            .toggleStyle(.checkbox)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 11)
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.dateFormat = "MMMM yyyy"
        return f.string(from: month)
    }

    private var scheduledSummary: String {
        let inMonth = dated.filter { cal.isDate($0.dueDate!, equalTo: month, toGranularity: .month) }
        let overdue = inMonth.filter(\.isOverdue).count
        var parts = ["\(inMonth.count) scheduled"]
        if overdue > 0 { parts.append("\(overdue) overdue") }
        return parts.joined(separator: " · ")
    }

    private func step(_ months: Int) {
        withAnimation(.snappy(duration: 0.15)) {
            month = cal.date(byAdding: .month, value: months, to: month) ?? month
        }
    }

    // MARK: - Grid

    private var weekdayStrip: some View {
        HStack(spacing: 0) {
            ForEach(Array(orderedWeekdaySymbols.enumerated()), id: \.offset) { index, symbol in
                Text(symbol.uppercased())
                    .font(.app(9.5, .semibold))
                    .foregroundStyle(isWeekendColumn(index) ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.25))
    }

    private var grid: some View {
        GeometryReader { proxy in
            let rows = gridDays.count / 7
            let rowHeight = max(84, proxy.size.height / CGFloat(max(rows, 1)))

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(gridDays, id: \.self) { day in
                        DayCell(day: day,
                                tasks: tasks(on: day),
                                isCurrentMonth: cal.isDate(day, equalTo: month, toGranularity: .month),
                                isToday: cal.isDateInToday(day),
                                composing: composingDay.map { cal.isDate($0, inSameDayAs: day) } ?? false,
                                draftTitle: $draftTitle,
                                onCompose: { beginCompose(on: day) },
                                onCommit: { commitCompose(on: day) },
                                onCancel: { composingDay = nil; draftTitle = "" },
                                onDrop: { reschedule($0, to: day) })
                        .frame(height: rowHeight)
                    }
                }
                .padding(Theme.gutter - 4)
            }
        }
    }

    private var orderedWeekdaySymbols: [String] {
        let symbols = cal.shortWeekdaySymbols
        let offset = cal.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    private func isWeekendColumn(_ index: Int) -> Bool {
        let weekday = (cal.firstWeekday - 1 + index) % 7 + 1
        return weekday == 1 || weekday == 7
    }

    /// Whole weeks covering the month, so the grid never has a ragged edge.
    private var gridDays: [Date] {
        let monthStart = cal.startOfMonth(for: month)
        let weekdayOfFirst = cal.component(.weekday, from: monthStart)
        let leading = (weekdayOfFirst - cal.firstWeekday + 7) % 7
        let gridStart = cal.date(byAdding: .day, value: -leading, to: monthStart)!
        let dayCount = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let cells = Int(ceil(Double(leading + dayCount) / 7.0)) * 7
        return (0..<cells).compactMap { cal.date(byAdding: .day, value: $0, to: gridStart) }
    }

    // MARK: - Data

    private var dated: [TaskItem] {
        tasks.filter { $0.dueDate != nil && (showCompleted || !$0.isDone) }
    }

    private func tasks(on day: Date) -> [TaskItem] {
        dated
            .filter { cal.isDate($0.dueDate!, inSameDayAs: day) }
            .sorted { lhs, rhs in
                if lhs.isDone != rhs.isDone { return !lhs.isDone }
                return lhs.priority.rawValue > rhs.priority.rawValue
            }
    }

    private var unscheduled: [TaskItem] {
        tasks
            .filter { $0.dueDate == nil && !$0.isDone }
            .sorted { $0.priority.rawValue > $1.priority.rawValue }
    }

    // MARK: - Actions

    private func reschedule(_ transfer: TaskTransfer, to day: Date) -> Bool {
        guard let task = TaskTransfer.resolve(transfer, in: context) else { return false }
        withAnimation(.snappy) {
            task.dueDate = cal.startOfDay(for: day)
            // A dated task sitting in the backlog is easy to miss on the day.
            if task.status == .backlog && cal.isDateInToday(day) {
                task.status = .today
            }
            task.updatedAt = Date()
            TaskEngine.save(context)
        }
        return true
    }

    private func beginCompose(on day: Date) {
        composingDay = day
        draftTitle = ""
    }

    private func commitCompose(on day: Date) {
        var draft = QuickParse.parse(draftTitle)
        guard !draft.isEmpty else { composingDay = nil; return }
        draft.dueDate = cal.startOfDay(for: day)
        if !draft.statusWasExplicit {
            draft.status = cal.isDateInToday(day) ? .today : .backlog
        }
        TaskEngine.create(draft, in: context)
        draftTitle = ""
        composingDay = nil
    }

    // MARK: - Unscheduled

    private var unscheduledStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "tray").font(.app(10)).foregroundStyle(.secondary)
                Text("No date").font(.app(11, .semibold))
                Text("\(unscheduled.count)")
                    .font(.app(9.5, .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
                Text("drag onto a day to schedule")
                    .font(.app(10.5))
                    .foregroundStyle(.tertiary)
                Spacer()
            }

            if unscheduled.isEmpty {
                Text(tasks.isEmpty ? "No tasks yet — add one from Today, or press + on a day."
                                   : "Everything has a date.")
                    .font(.app(11)).foregroundStyle(.tertiary)
                    .padding(.vertical, 3)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(unscheduled.prefix(30)) { task in
                            UnscheduledChip(task: task)
                                .onTapGesture { app.select(task) }
                        }
                    }
                    .padding(.bottom, 2)
                }
                .scrollIndicators(.never)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 9)
        .frame(maxHeight: 96)
    }
}

// MARK: - Day cell

private struct DayCell: View {
    let day: Date
    let tasks: [TaskItem]
    let isCurrentMonth: Bool
    let isToday: Bool
    let composing: Bool
    @Binding var draftTitle: String
    var onCompose: () -> Void
    var onCommit: () -> Void
    var onCancel: () -> Void
    var onDrop: (TaskTransfer) -> Bool

    @Environment(AppState.self) private var app
    @State private var hovering = false
    @State private var targeted = false
    @FocusState private var composeFocused: Bool

    private var dayNumber: String {
        "\(Calendar.current.component(.day, from: day))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            header

            if composing {
                TextField("Task…", text: $draftTitle)
                    .textFieldStyle(.plain)
                    .font(.app(10.5))
                    .focused($composeFocused)
                    .onSubmit(onCommit)
                    .onExitCommand(perform: onCancel)
                    .padding(.horizontal, 5).padding(.vertical, 3)
                    .background(.background, in: RoundedRectangle(cornerRadius: 4))
                    .onAppear { composeFocused = true }
            }

            ForEach(tasks.prefix(composing ? 2 : 3)) { task in
                TaskPill(task: task)
                    .onTapGesture { app.select(task) }
            }

            let shown = composing ? 2 : 3
            if tasks.count > shown {
                Text("+\(tasks.count - shown) more")
                    .font(.app(9))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 3)
            }

            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(background)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(targeted ? Color.accentColor
                              : (isToday ? Color.accentColor.opacity(0.55) : .clear),
                              lineWidth: targeted ? 2 : 1.5)
        }
        .opacity(isCurrentMonth ? 1 : 0.42)
        .onHover { hovering = $0 }
        .dropDestination(for: TaskTransfer.self) { items, _ in
            guard let first = items.first else { return false }
            return onDrop(first)
        } isTargeted: { targeted = $0 }
    }

    private var header: some View {
        HStack(spacing: 3) {
            Text(dayNumber)
                .font(.app(11, isToday ? .bold : .medium).monospacedDigit())
                .foregroundStyle(isToday ? Color.accentColor : .primary)
            Spacer()
            if hovering && !composing {
                Button(action: onCompose) {
                    Image(systemName: "plus")
                        .font(.app(9, .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Add a task on this day")
            }
        }
    }

    private var isWeekend: Bool {
        Calendar.current.isDateInWeekend(day)
    }

    private var background: Color {
        if isToday { return Color.accentColor.opacity(0.12) }
        if !isCurrentMonth { return Color.primary.opacity(0.015) }
        // Weekends sit back a touch so the working week reads as the foreground.
        return isWeekend ? Color.primary.opacity(0.065) : Color.primary.opacity(0.03)
    }
}

// MARK: - Pills

private struct TaskPill: View {
    let task: TaskItem
    @Environment(AppState.self) private var app

    private var accent: Color {
        task.isDone ? .green : (task.isOverdue ? .red : Palette.accent(for: task))
    }

    var body: some View {
        HStack(spacing: 4) {
            // Height is explicit: a Shape given only a width is vertically
            // flexible and stretches the whole pill to fill the day cell.
            RoundedRectangle(cornerRadius: 1.5)
                .fill(accent)
                .frame(width: 2.5, height: 11)
            Text(task.title)
                .font(.app(10, .medium))
                .strikethrough(task.isDone, color: .secondary)
                .foregroundStyle(task.isDone ? AnyShapeStyle(.secondary) : AnyShapeStyle(accent))
                .lineLimit(1)
            Spacer(minLength: 0)
            if task.priority.rawValue >= Priority.high.rawValue && !task.isDone {
                Image(systemName: "flag.fill")
                    .font(.app(6))
                    .foregroundStyle(task.priority.tint)
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 2.5)
        .background {
            RoundedRectangle(cornerRadius: 4)
                .fill(accent.opacity(app.selection === task ? 0.34 : 0.15))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(app.selection === task ? accent : .clear, lineWidth: 1)
        }
        .contentShape(Rectangle())
        .draggable(TaskTransfer(id: task.persistentModelID.hashValue, title: task.title)) {
            Text(task.title).padding(6)
        }
        .help(task.title)
    }
}

private struct UnscheduledChip: View {
    let task: TaskItem

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Palette.accent(for: task)).frame(width: 6, height: 6)
            Text(task.title)
                .font(.app(11, .medium))
                .foregroundStyle(Palette.accent(for: task))
                .lineLimit(1)
        }
        .padding(.horizontal, Theme.cardPadding).padding(.vertical, 5)
        .background(Palette.accent(for: task).opacity(0.16), in: Capsule())
        .overlay { Capsule().strokeBorder(Palette.accent(for: task).opacity(0.35), lineWidth: 1) }
        .contentShape(Capsule())
        .draggable(TaskTransfer(id: task.persistentModelID.hashValue, title: task.title)) {
            Text(task.title).padding(6)
        }
    }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? date
    }
}
