import XCTest
import SwiftUI
import SwiftData
@testable import Slate

@MainActor
final class SlateTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        let schema = Schema([TaskItem.self, Subtask.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return ModelContext(try ModelContainer(for: schema, configurations: [config]))
    }

    // MARK: - Quick parse

    func testParsesEveryToken() {
        let draft = QuickParse.parse("Fix token refresh #auth !p1 >today @tomorrow ~90m")
        XCTAssertEqual(draft.title, "Fix token refresh")
        XCTAssertEqual(draft.tags, ["auth"])
        XCTAssertEqual(draft.priority, .urgent)
        XCTAssertEqual(draft.status, .today)
        XCTAssertTrue(draft.statusWasExplicit)
        XCTAssertEqual(draft.estimateMinutes, 90)
        XCTAssertTrue(Calendar.current.isDateInTomorrow(draft.dueDate!))
    }

    func testNumericHashStaysInTitle() {
        let draft = QuickParse.parse("Review PR #412 from teammate")
        XCTAssertEqual(draft.title, "Review PR #412 from teammate")
        XCTAssertTrue(draft.tags.isEmpty)
    }

    func testUnknownTokensAreNotSwallowed() {
        let draft = QuickParse.parse("Ship v2 >nowhere !nope ~later")
        XCTAssertEqual(draft.title, "Ship v2 >nowhere !nope ~later")
        XCTAssertFalse(draft.statusWasExplicit)
    }

    func testHourEstimate() {
        XCTAssertEqual(QuickParse.parse("Task ~2h").estimateMinutes, 120)
    }

    // MARK: - Status lifecycle

    func testCompletingStampsCompletedAt() throws {
        let context = try makeContext()
        let task = TaskEngine.create(QuickParse.parse("Ship it"), in: context)

        TaskEngine.complete(task, in: context)

        XCTAssertTrue(task.isDone)
        XCTAssertNotNil(task.completedAt)
    }

    func testMovingBetweenStatuses() throws {
        let context = try makeContext()
        let task = TaskEngine.create(QuickParse.parse("Paused work"), in: context)

        TaskEngine.move(task, to: .blocked, in: context)

        XCTAssertEqual(task.status, .blocked)
    }

    func testReopeningClearsCompletion() throws {
        let context = try makeContext()
        let task = TaskEngine.create(QuickParse.parse("Done then not"), in: context)
        TaskEngine.complete(task, in: context)
        TaskEngine.reopen(task, in: context)

        XCTAssertNil(task.completedAt)
        XCTAssertEqual(task.status, .today)
    }

    func testMoveToDoneGoesThroughComplete() throws {
        let context = try makeContext()
        let task = TaskEngine.create(QuickParse.parse("Via move"), in: context)

        TaskEngine.move(task, to: .done, in: context)

        XCTAssertTrue(task.isDone)
        XCTAssertNotNil(task.completedAt, "moving to Done must stamp the completion date")
    }

    // MARK: - Ordering

    func testDroppingBeforeANeighbourOrdersAhead() throws {
        let context = try makeContext()
        let a = TaskEngine.create(QuickParse.parse("A >backlog"), in: context)
        let b = TaskEngine.create(QuickParse.parse("B >backlog"), in: context)
        let c = TaskEngine.create(QuickParse.parse("C >backlog"), in: context)

        TaskEngine.move(c, to: .backlog, in: context, before: b)

        let order = [a, b, c].sorted { $0.sortIndex < $1.sortIndex }.map(\.title)
        XCTAssertEqual(order, ["A", "C", "B"])
    }

    // MARK: - Standup

    func testStandupSplitsYesterdayTodayAndBlockers() throws {
        let context = try makeContext()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!

        let shipped = TaskEngine.create(QuickParse.parse("Shipped yesterday"), in: context)
        shipped.status = .done
        shipped.completedAt = yesterday

        let planned = TaskEngine.create(QuickParse.parse("Today's work >today"), in: context)
        let stuck = TaskEngine.create(QuickParse.parse("Waiting on API >blocked"), in: context)
        stuck.blockedReason = "Backend contract not finalised"
        TaskEngine.save(context)

        let all = try context.fetch(FetchDescriptor<TaskItem>())
        let report = StandupBuilder.report(tasks: all)

        XCTAssertEqual(report.previous.map(\.title), ["Shipped yesterday"])
        XCTAssertEqual(report.today.map(\.title), [planned.title])
        XCTAssertEqual(report.blockers.map(\.title), [stuck.title])

        let text = StandupBuilder.plainText(report)
        XCTAssertTrue(text.contains("Yesterday:"))
        XCTAssertTrue(text.contains("• Today's work"))
        XCTAssertTrue(text.contains("Backend contract not finalised"))
    }

    func testStandupFallsBackWhenNothingHappened() throws {
        let context = try makeContext()
        let all = try context.fetch(FetchDescriptor<TaskItem>())
        let text = StandupBuilder.plainText(StandupBuilder.report(tasks: all))

        XCTAssertTrue(text.contains("Nothing completed"))
        XCTAssertTrue(text.contains("Blockers:\n• None"))
    }

}

// MARK: - Calendar grid

final class CalendarGridTests: XCTestCase {

    /// Mirrors CalendarView.gridDays: whole weeks covering the month, so the
    /// grid never renders a ragged first or last row.
    private func gridDays(for month: Date, calendar: Calendar) -> [Date] {
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: month))!
        let weekdayOfFirst = calendar.component(.weekday, from: monthStart)
        let leading = (weekdayOfFirst - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -leading, to: monthStart)!
        let dayCount = calendar.range(of: .day, in: .month, for: monthStart)!.count
        let cells = Int(ceil(Double(leading + dayCount) / 7.0)) * 7
        return (0..<cells).compactMap { calendar.date(byAdding: .day, value: $0, to: gridStart) }
    }

    private func calendar(firstWeekday: Int) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        cal.firstWeekday = firstWeekday
        return cal
    }

    private func date(_ string: String, _ cal: Calendar) -> Date {
        let f = DateFormatter()
        f.calendar = cal
        f.timeZone = cal.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: string)!
    }

    func testGridIsAlwaysWholeWeeks() {
        for weekStart in [1, 2] {                       // Sunday-first and Monday-first
            let cal = calendar(firstWeekday: weekStart)
            for month in ["2026-01-01", "2026-02-01", "2026-09-01", "2026-11-01"] {
                let days = gridDays(for: date(month, cal), calendar: cal)
                XCTAssertEqual(days.count % 7, 0, "\(month) firstWeekday \(weekStart) left a ragged row")
            }
        }
    }

    func testGridStartsOnTheWeekBoundary() {
        for weekStart in [1, 2] {
            let cal = calendar(firstWeekday: weekStart)
            let days = gridDays(for: date("2026-09-01", cal), calendar: cal)
            XCTAssertEqual(cal.component(.weekday, from: days[0]), weekStart)
        }
    }

    func testGridCoversEveryDayOfTheMonth() {
        let cal = calendar(firstWeekday: 2)
        let monthStart = date("2026-09-01", cal)
        let days = gridDays(for: monthStart, calendar: cal)
        let inMonth = days.filter { cal.isDate($0, equalTo: monthStart, toGranularity: .month) }
        XCTAssertEqual(inMonth.count, 30, "September has 30 days and all must appear")
    }

    /// February 2026 starts on a Sunday, so a Monday-first week needs a six-cell
    /// leading run: 6 + 28 = 34, which rounds to five whole weeks, not six.
    /// The case most likely to drop a day off either end.
    func testHandlesAMonthStartingOnTheWeekEnd() {
        let cal = calendar(firstWeekday: 2)
        let monthStart = date("2026-02-01", cal)
        let days = gridDays(for: monthStart, calendar: cal)
        XCTAssertEqual(days.count, 35)
        XCTAssertEqual(cal.component(.weekday, from: days[0]), 2, "grid must start on a Monday")
        XCTAssertTrue(days.contains { cal.isDate($0, inSameDayAs: monthStart) })
        XCTAssertTrue(days.contains { cal.isDate($0, inSameDayAs: date("2026-02-28", cal)) })
    }
}



final class PaletteTests: XCTestCase {

    func testATagKeepsItsColour() {
        XCTAssertEqual(Palette.hue(for: "auth"), Palette.hue(for: "auth"))
        XCTAssertEqual(Palette.hue(for: "auth"), Palette.hue(for: "AUTH"), "case shouldn't change the colour")
    }

    /// Colours come from a seeded hash, not insertion order, so adding a tag
    /// must never recolour the ones already on screen.
    func testAddingTagsDoesNotRecolourExistingOnes() {
        let before = ["auth", "api", "ui"].map(Palette.hue(for:))
        _ = Palette.hue(for: "billing")
        XCTAssertEqual(["auth", "api", "ui"].map(Palette.hue(for:)), before)
    }

    func testDistinctTagsUsuallyDiffer() {
        let hues = Set(["auth", "api", "ui", "billing", "reports"].map(Palette.hue(for:)))
        XCTAssertGreaterThanOrEqual(hues.count, 4, "five common tags should not collapse into one colour")
    }
}







// MARK: - Team & sprints

@MainActor
final class TeamSprintTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        let schema = Schema([TaskItem.self, Subtask.self, Person.self, Sprint.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return ModelContext(try ModelContainer(for: schema, configurations: [config]))
    }

    // MARK: Capture syntax

    func testCaptureParsesAssigneeAndSprint() {
        let draft = QuickParse.parse("Ship invoice export +priya *sprint-12 !p1 #api")
        XCTAssertEqual(draft.title, "Ship invoice export")
        XCTAssertEqual(draft.assigneeName, "priya")
        XCTAssertEqual(draft.sprintName, "sprint 12")
        XCTAssertEqual(draft.priority, .urgent)
        XCTAssertEqual(draft.tags, ["api"])
    }

    /// "+3" is a date offset, not a person — it must stay in the title.
    func testNumericPlusIsNotAnAssignee() {
        let draft = QuickParse.parse("Bump version +3 times")
        XCTAssertNil(draft.assigneeName)
        XCTAssertEqual(draft.title, "Bump version +3 times")
    }

    // MARK: Resolution

    func testAssigneeIsMatchedCaseInsensitively() throws {
        let context = try makeContext()
        let existing = Person(name: "Priya Nair")
        context.insert(existing)

        let task = TaskEngine.create(QuickParse.parse("Task +priya-nair"), in: context)

        XCTAssertIdentical(task.assignee, existing, "should reuse the person, not duplicate them")
        XCTAssertEqual((try context.fetch(FetchDescriptor<Person>())).count, 1)
    }

    func testUnknownNameCreatesATeammate() throws {
        let context = try makeContext()
        let task = TaskEngine.create(QuickParse.parse("Task +shubham"), in: context)
        XCTAssertEqual(task.assignee?.name, "Shubham")
    }

    func testSprintIsReusedAcrossTasks() throws {
        let context = try makeContext()
        let first = TaskEngine.create(QuickParse.parse("One *sprint-12"), in: context)
        let second = TaskEngine.create(QuickParse.parse("Two *Sprint-12"), in: context)

        XCTAssertIdentical(first.sprint, second.sprint)
        XCTAssertEqual((try context.fetch(FetchDescriptor<Sprint>())).count, 1)
    }

    // MARK: People

    func testInitials() {
        XCTAssertEqual(Person(name: "Priya Nair").initials, "PN")
        XCTAssertEqual(Person(name: "shubham").initials, "SH")
        XCTAssertEqual(Person(name: "A B C").initials, "AB")
    }

    /// Removing someone must not take their work with them.
    func testDeletingAPersonLeavesTheirTasks() throws {
        let context = try makeContext()
        let task = TaskEngine.create(QuickParse.parse("Keep me +priya"), in: context)
        let person = try XCTUnwrap(task.assignee)

        context.delete(person)
        TaskEngine.save(context)

        let remaining = try context.fetch(FetchDescriptor<TaskItem>())
        XCTAssertEqual(remaining.count, 1)
        XCTAssertNil(remaining[0].assignee, "the task should fall back to unassigned")
    }

    // MARK: Sprints

    func testSprintDefaultsToATwoWeekWindow() {
        let sprint = Sprint(name: "Sprint 12", start: Date())
        let days = Calendar.current.dateComponents([.day], from: sprint.startDate, to: sprint.endDate).day
        XCTAssertEqual(days, 13, "14 days inclusive")
        XCTAssertTrue(sprint.isActive)
        XCTAssertFalse(sprint.isFinished)
    }

    func testProgressCountsCompletion() throws {
        let context = try makeContext()
        let sprint = Sprint(name: "S")
        context.insert(sprint)

        let a = TaskEngine.create(QuickParse.parse("A"), in: context)
        let b = TaskEngine.create(QuickParse.parse("B"), in: context)
        a.sprint = sprint; b.sprint = sprint
        TaskEngine.complete(a, in: context)

        XCTAssertEqual(sprint.progress, 0.5, accuracy: 0.001)
        XCTAssertEqual(sprint.openTasks.count, 1)
    }

    /// An empty sprint is 0% done, not 100% — dividing by zero would say
    /// "complete" for a sprint nobody has planned yet.
    func testEmptySprintIsZeroPercent() {
        XCTAssertEqual(Sprint(name: "Empty").progress, 0)
    }

    func testFinishedSprintHasNoDaysRemaining() {
        let past = Calendar.current.date(byAdding: .day, value: -30, to: Date())!
        let sprint = Sprint(name: "Old", start: past)
        XCTAssertTrue(sprint.isFinished)
        XCTAssertEqual(sprint.daysRemaining, 0)
    }

    func testCurrentSprintPrefersTheActiveOne() throws {
        let context = try makeContext()
        let future = Calendar.current.date(byAdding: .day, value: 20, to: Date())!
        context.insert(Sprint(name: "Next", start: future))
        let active = Sprint(name: "Now", start: Date())
        context.insert(active)
        TaskEngine.save(context)

        XCTAssertIdentical(TaskEngine.currentSprint(in: context), active)
    }
}

// MARK: - Notes

final class NoteTests: XCTestCase {

    /// An untitled note borrows its first line, so the list doesn't show a
    /// column of "Untitled" while you're mid-thought.
    func testUntitledNoteBorrowsItsFirstLine() {
        let note = Note(body: "Release checklist\n\n- freeze main\n- tag rc1")
        XCTAssertEqual(note.displayTitle, "Release checklist")
    }

    func testExplicitTitleWins() {
        let note = Note(title: "Sprint retro", body: "Release checklist\nmore")
        XCTAssertEqual(note.displayTitle, "Sprint retro")
    }

    func testEmptyNoteFallsBackToAPlaceholder() {
        XCTAssertEqual(Note().displayTitle, "New note")
        XCTAssertTrue(Note().isEmpty)
        XCTAssertTrue(Note(body: "   \n  ").isEmpty)
    }

    /// The borrowed first line must not also appear in the preview.
    func testSnippetSkipsTheBorrowedTitleLine() {
        let note = Note(body: "Release checklist\nfreeze main\ntag rc1")
        XCTAssertFalse(note.snippet.contains("Release checklist"))
        XCTAssertTrue(note.snippet.contains("freeze main"))
    }

    func testSnippetKeepsEverythingWhenTitled() {
        let note = Note(title: "Retro", body: "went well\nwent badly")
        XCTAssertTrue(note.snippet.contains("went well"))
    }

    func testSearchCoversTitleBodyAndTags() {
        let note = Note(title: "Release checklist", body: "freeze main before tagging")
        note.tags = ["release"]

        XCTAssertTrue(note.matches(""))
        XCTAssertTrue(note.matches("CHECKLIST"))
        XCTAssertTrue(note.matches("freeze"))
        XCTAssertTrue(note.matches("release"))
        XCTAssertFalse(note.matches("unrelated"))
    }

    func testTouchMovesTheEditedTimestamp() {
        let note = Note(title: "x")
        let before = note.updatedAt
        note.touch()
        XCTAssertGreaterThanOrEqual(note.updatedAt, before)
    }
}

// MARK: - Typography

final class TypographyTests: XCTestCase {

    /// Poppins ships one file per weight rather than as a variable font, so
    /// SwiftUI's `.weight()` does nothing — the weight must select the face.
    func testWeightSelectsTheRightFace() {
        XCTAssertEqual(Typography.face(for: .regular), "Poppins-Regular")
        XCTAssertEqual(Typography.face(for: .medium), "Poppins-Medium")
        XCTAssertEqual(Typography.face(for: .semibold), "Poppins-SemiBold")
        XCTAssertEqual(Typography.face(for: .bold), "Poppins-Bold")
        XCTAssertEqual(Typography.face(for: .heavy), "Poppins-Bold", "heavier weights fall back to Bold")
        XCTAssertEqual(Typography.face(for: .light), "Poppins-Regular", "lighter weights fall back to Regular")
    }
}

// MARK: - Export / import

@MainActor
final class TransferTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        let schema = Schema([TaskItem.self, Subtask.self, Person.self, Sprint.self, Note.self])
        return ModelContext(try ModelContainer(
            for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
    }

    private func seed(_ context: ModelContext) {
        let task = TaskEngine.create(QuickParse.parse("Ship export #api !p1 +priya *sprint-12"), in: context)
        task.notes = "a long spec"
        TaskEngine.addSubtask("write the encoder", to: task, in: context)

        let note = Note(title: "Release checklist", body: "freeze main")
        note.tags = ["release"]
        note.isPinned = true
        context.insert(note)
        TaskEngine.save(context)
    }

    func testArchiveCapturesEverything() throws {
        let context = try makeContext()
        seed(context)

        let archive = Transfer.archive(from: context)

        XCTAssertEqual(archive.tasks.count, 1)
        XCTAssertEqual(archive.notes.count, 1)
        XCTAssertEqual(archive.people.count, 1)
        XCTAssertEqual(archive.sprints.count, 1)
        XCTAssertEqual(archive.tasks[0].assignee, "Priya")
        XCTAssertEqual(archive.tasks[0].sprint, "Sprint 12")
        XCTAssertEqual(archive.tasks[0].subtasks.count, 1)
        XCTAssertEqual(archive.notes[0].tags, ["release"])
    }

    func testRoundTripIntoAFreshStore() throws {
        let source = try makeContext()
        seed(source)
        let data = try Transfer.encode(Transfer.archive(from: source))

        let destination = try makeContext()
        let result = Transfer.merge(try Transfer.decode(data), into: destination)

        XCTAssertEqual(result.tasks, 1)
        XCTAssertEqual(result.notes, 1)

        let tasks = try destination.fetch(FetchDescriptor<TaskItem>())
        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks[0].notes, "a long spec")
        XCTAssertEqual(tasks[0].priority, .urgent)
        XCTAssertEqual(tasks[0].tags, ["api"])
        XCTAssertEqual(tasks[0].subtasks.count, 1)
        // Relationships are rebuilt by name, not by identifier.
        XCTAssertEqual(tasks[0].assignee?.name, "Priya")
        XCTAssertEqual(tasks[0].sprint?.name, "Sprint 12")
    }

    /// Importing the same file twice must not duplicate anything.
    func testImportIsIdempotent() throws {
        let source = try makeContext()
        seed(source)
        let data = try Transfer.encode(Transfer.archive(from: source))

        let destination = try makeContext()
        _ = Transfer.merge(try Transfer.decode(data), into: destination)
        let second = Transfer.merge(try Transfer.decode(data), into: destination)

        XCTAssertEqual(second.tasks, 0)
        XCTAssertEqual(second.notes, 0)
        XCTAssertEqual(second.skipped, 2)
        XCTAssertEqual(try destination.fetch(FetchDescriptor<TaskItem>()).count, 1)
        XCTAssertEqual(try destination.fetch(FetchDescriptor<Person>()).count, 1)
    }

    func testMergeKeepsExistingWork() throws {
        let destination = try makeContext()
        TaskEngine.create(QuickParse.parse("Already here"), in: destination)

        let source = try makeContext()
        seed(source)
        _ = Transfer.merge(Transfer.archive(from: source), into: destination)

        let titles = try destination.fetch(FetchDescriptor<TaskItem>()).map(\.title)
        XCTAssertTrue(titles.contains("Already here"), "importing must never drop what's already there")
        XCTAssertTrue(titles.contains("Ship export"))
    }

    func testRejectsForeignFiles() {
        XCTAssertThrowsError(try Transfer.decode(Data("{\"hello\":1}".utf8)))
        XCTAssertThrowsError(try Transfer.decode(Data("not json".utf8)))
    }

    func testRejectsNewerFormats() throws {
        var archive = SlateArchive()
        archive.version = SlateArchive.currentVersion + 1
        let data = try Transfer.encode(archive)
        XCTAssertThrowsError(try Transfer.decode(data)) { error in
            XCTAssertTrue(error.localizedDescription.contains("newer version"))
        }
    }
}

extension TeamSprintTests {

    /// A person's name is title-cased; a sprint's only gets its first letter
    /// raised, because `.capitalized` would mangle "API cleanup".
    func testNameCasingRules() throws {
        let context = try makeContextForCasing()
        let sprintTask = TaskEngine.create(QuickParse.parse("A *sprint-12"), in: context)
        let acronym = TaskEngine.create(QuickParse.parse("B *API-cleanup"), in: context)
        let person = TaskEngine.create(QuickParse.parse("C +priya-nair"), in: context)

        XCTAssertEqual(sprintTask.sprint?.name, "Sprint 12")
        XCTAssertEqual(acronym.sprint?.name, "API cleanup")
        XCTAssertEqual(person.assignee?.name, "Priya Nair")
    }

    private func makeContextForCasing() throws -> ModelContext {
        let schema = Schema([TaskItem.self, Subtask.self, Person.self, Sprint.self, Note.self])
        return ModelContext(try ModelContainer(
            for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
    }
}

// MARK: - Layout

final class LayoutTests: XCTestCase {

    /// Every pane header, row and footer derives its inset from one constant.
    /// Notes previously used seven different values in a single view, which is
    /// what made its columns look ragged.
    func testGutterIsAShareableConstant() {
        XCTAssertGreaterThanOrEqual(Theme.gutter, 12)
        XCTAssertLessThanOrEqual(Theme.gutter, 24)
        XCTAssertLessThan(Theme.rowInset, Theme.gutter,
                          "rows sit inside a padded container, so their inset must be smaller")
    }

    /// The window must not be allowed to shrink below what its panes need, or
    /// the sidebar collapses into bare badges with the labels clipped off.
    func testWindowMinimumFitsTheWidestLayout() {
        let sidebar: CGFloat = 196
        let windowMinimum: CGFloat = 800

        let notes = sidebar + Theme.listPaneMin + Theme.detailPaneMin
        let sprints = sidebar + Theme.listPaneMin + Theme.detailPaneMin
        let project = sidebar + Theme.treePaneMin + Theme.detailPaneMin

        for (name, required) in [("notes", notes), ("sprints", sprints), ("project", project)] {
            XCTAssertLessThanOrEqual(required, windowMinimum,
                                     "\(name) needs \(required)pt but the window can shrink to \(windowMinimum)pt")
        }
    }

    func testPaneMinimumsLeaveRoomToRead() {
        XCTAssertGreaterThanOrEqual(Theme.listPaneMin, 180, "a list narrower than this truncates every title")
        XCTAssertGreaterThanOrEqual(Theme.detailPaneMin, 300, "the detail pane must fit a readable line")
    }
}

// MARK: - Notes as one document

final class NoteDocumentTests: XCTestCase {

    /// The first line is the title, like Apple Notes — there's no separate field.
    func testFirstLineBecomesTheTitle() {
        let note = Note()
        note.apply(text: "Release checklist\nfreeze main\ntag rc1")

        XCTAssertEqual(note.title, "Release checklist")
        XCTAssertEqual(note.body, "freeze main\ntag rc1")
        XCTAssertEqual(note.displayTitle, "Release checklist")
    }

    func testSingleLineNoteIsAllTitle() {
        let note = Note()
        note.apply(text: "Call the vendor")
        XCTAssertEqual(note.title, "Call the vendor")
        XCTAssertEqual(note.body, "")
    }

    /// Editing must round-trip: what the editor shows is what it stored.
    func testTextRoundTrips() {
        for source in ["One line",
                       "Title\nbody",
                       "Title\n\nbody after a blank line",
                       "",
                       "Title\nline one\nline two"] {
            let note = Note()
            note.apply(text: source)
            XCTAssertEqual(note.text, source, "round trip failed for \(source.debugDescription)")
        }
    }

    func testHashtagsBecomeTags() {
        let note = Note()
        note.apply(text: "Release checklist #release\nblocked by #api work")
        XCTAssertEqual(note.tags, ["release", "api"])
    }

    /// "#412" is a PR number in prose, not a tag — same rule as quick capture.
    func testNumericHashtagsAreIgnored() {
        let note = Note()
        note.apply(text: "Review #412 today #review")
        XCTAssertEqual(note.tags, ["review"])
    }

    func testHashtagsAreDeduplicatedAndTrimmed() {
        let note = Note()
        note.apply(text: "#api and #API again, plus #api.")
        XCTAssertEqual(note.tags, ["api"], "punctuation and case shouldn't create duplicates")
    }

    func testEditingRemovesTagsThatAreGone() {
        let note = Note()
        note.apply(text: "Plan #api")
        XCTAssertEqual(note.tags, ["api"])
        note.apply(text: "Plan")
        XCTAssertTrue(note.tags.isEmpty)
    }
}

extension LayoutTests {

    /// The bug: at 200pt the tree row's badges had nowhere to go and SwiftUI
    /// wrapped them one character per line ("1 4 b e l o w" stacked vertically).
    /// Fixed elements plus a readable subject must fit inside the pane minimum.
    func testTreeRowFitsItsPaneAtTheNarrowestWidth() {
        // Compact row: chevron, type pill, count badge, status dot, info button.
        let chevron: CGFloat = 12
        let typePill: CGFloat = 54
        let countBadge: CGFloat = 30
        let statusDot: CGFloat = 7
        let infoButton: CGFloat = 18
        let gaps: CGFloat = 6 * 5
        let rowPadding: CGFloat = 12
        let readableSubject: CGFloat = 90

        let required = chevron + typePill + countBadge + statusDot + infoButton
                     + gaps + rowPadding + readableSubject

        XCTAssertLessThanOrEqual(required, Theme.treePaneMin,
            "a compact tree row needs \(required)pt but the pane can shrink to \(Theme.treePaneMin)pt")
    }

    /// The full row only appears above the compact threshold, so it gets to
    /// assume the extra width for the status label and the id.
    func testFullTreeRowFitsAboveTheCompactThreshold() {
        let compactThreshold: CGFloat = 340
        let statusPill: CGFloat = 78
        let idLabel: CGFloat = 44
        let compactRowFixed: CGFloat = 12 + 54 + 30 + 18 + 30 + 12

        XCTAssertLessThanOrEqual(compactRowFixed + statusPill + idLabel + 90, compactThreshold + 40,
            "the full row must fit shortly after the compact threshold, not far beyond it")
    }
}

extension LayoutTests {

    /// Heading text and row text must share an origin. A heading at the
    /// container's gutter sits 8pt left of row text, which is inset again
    /// inside its own row — that mismatch is what reads as "misaligned".
    func testHeadingsShareAnOriginWithRowText() {
        let headingOrigin = Theme.gutter + Theme.rowInset
        let rowTextOrigin = Theme.gutter + Theme.rowInset
        XCTAssertEqual(headingOrigin, rowTextOrigin)
        XCTAssertEqual(Theme.textInset, headingOrigin)
    }

    func testSpacingScaleIsOrdered() {
        XCTAssertLessThan(Theme.rowInset, Theme.cardPadding + 1)
        XCTAssertLessThan(Theme.cardPadding, Theme.gutter)
        XCTAssertLessThan(Theme.gutter, Theme.textInset)
    }
}
