import XCTest
import SwiftUI
@testable import Slate

// MARK: - Notes

final class NoteTests: XCTestCase {

    /// An untitled note borrows its first line, so the list doesn't show a
    /// column of "Untitled" while you're mid-thought.
    func testUntitledNoteBorrowsItsFirstLine() {
        XCTAssertEqual(Note(body: "Release checklist\n\n- freeze main").displayTitle, "Release checklist")
        XCTAssertEqual(Note(title: "Sprint retro", body: "Release checklist").displayTitle, "Sprint retro")
        XCTAssertEqual(Note().displayTitle, "New note")
    }

    func testSnippetIsTheFirstLineWithWords() {
        XCTAssertEqual(Note(title: "Agenda", body: "\n-\n- Lock scope\n- Freeze").snippet, "Lock scope")
        XCTAssertEqual(Note(body: "Release checklist\nfreeze main").snippet, "freeze main", "the borrowed title isn't repeated")
        XCTAssertEqual(Note(title: "Empty").snippet, "No additional text")
    }

    func testShareTextIsTitleThenBody() {
        XCTAssertEqual(Note(title: "Agenda", body: "- scope\n- dates\n").shareText, "Agenda\n\n- scope\n- dates")
        XCTAssertEqual(Note(title: "Just a title").shareText, "Just a title")
        XCTAssertEqual(Note(body: "no title here").shareText, "no title here")
    }

    func testNewNotesStartInPersonal() {
        XCTAssertEqual(Note().folder, "personal")
    }

    func testNewFoldersGetUniqueNames() {
        XCTAssertEqual(SlateState.nextFolderName(after: ["All notes", "Meetings"]), "New folder")
        XCTAssertEqual(SlateState.nextFolderName(after: ["New folder"]), "New folder 2")
        XCTAssertEqual(SlateState.nextFolderName(after: ["New folder", "New folder 2"]), "New folder 3")
    }

    func testSearchCoversTitleAndBody() {
        let note = Note(title: "Release checklist", body: "freeze main before tagging")
        XCTAssertTrue(note.matches(""))
        XCTAssertTrue(note.matches("CHECKLIST"))
        XCTAssertTrue(note.matches("freeze"))
        XCTAssertFalse(note.matches("unrelated"))
    }
}

final class TypographyTests: XCTestCase {

    /// Figtree ships one file per weight, so the weight must select the face.
    func testWeightSelectsTheRightFace() {
        XCTAssertEqual(Typography.face(for: .regular), "Figtree-Regular")
        XCTAssertEqual(Typography.face(for: .semibold), "Figtree-SemiBold")
        XCTAssertEqual(Typography.face(for: .heavy), "Figtree-Bold")
        XCTAssertEqual(Typography.face(for: .light), "Figtree-Regular")
    }
}

// MARK: - Lists

final class ListContinuationTests: XCTestCase {

    private func next(_ line: String) -> ListContinuation.Action? { ListContinuation.onReturn(line)?.action }

    func testNumbersCount() {
        XCTAssertEqual(next("1. Buy milk"), .continueList("2. "))
        XCTAssertEqual(next("9) step"), .continueList("10) "))
        XCTAssertEqual(next("    3. nested"), .continueList("    4. "), "indent is kept")
    }

    func testRomanNumeralsCount() {
        XCTAssertEqual(next("i. one"), .continueList("ii. "))
        XCTAssertEqual(next("iii. three"), .continueList("iv. "))
        XCTAssertEqual(next("viii. eight"), .continueList("ix. "))
        XCTAssertEqual(next("IX. nine"), .continueList("X. "), "capitals stay capital")
        XCTAssertNil(next("iiii. four"), "not a numeral, so not a list")
    }

    func testBulletsRepeat() {
        XCTAssertEqual(next("- item"), .continueList("- "))
        XCTAssertEqual(next("* item"), .continueList("* "))
        XCTAssertEqual(next("• item"), .continueList("• "))
    }

    /// Typing "1." and pressing Return starts a list, as in Apple Notes.
    func testABareFirstMarkerStartsAList() {
        XCTAssertEqual(next("1."), .continueList("2. "))
        XCTAssertEqual(next("i."), .continueList("ii. "))
    }

    /// Return on an empty item ends the list instead of adding another.
    func testAnEmptyItemEndsTheList() {
        XCTAssertEqual(next("2. "), .endList)
        XCTAssertEqual(next("ii. "), .endList)
        XCTAssertEqual(next("- "), .endList)
        XCTAssertEqual(next("  - "), .endList)
    }

    func testProseIsLeftAlone() {
        XCTAssertNil(next("1.5 GB free"))
        XCTAssertNil(next("-"), "a lone dash is a dash")
        XCTAssertNil(next("-5 degrees"))
        XCTAssertNil(next("Notes from Tuesday"))
        XCTAssertNil(next(""))
        XCTAssertNil(next("video. call"), "words made of v, i, d aren't numerals")
    }

    /// Return before the marker's end is an ordinary Return.
    func testMarkerLength() {
        XCTAssertEqual(ListContinuation.onReturn("12. x")?.markerLength, 4)
        XCTAssertEqual(ListContinuation.onReturn("  • x")?.markerLength, 4)
        XCTAssertEqual(ListContinuation.onReturn("1.")?.markerLength, 2)
    }
}

// MARK: - Formatting

final class RichTextTests: XCTestCase {

    /// Whatever formatting is in the editor comes back the same after saving.
    func testFormattingSurvivesASaveAndLoad() {
        let runs = [
            StyleRun(start: 0, length: 5, bold: true),
            StyleRun(start: 6, length: 4, italic: true, strike: true, color: "sage"),
            StyleRun(start: 11, length: 3, underline: true, highlight: "yellow")
        ]
        let text = RichText.attributed("Hello there you all", runs: runs)
        XCTAssertEqual(RichText.runs(in: text), runs)
        XCTAssertEqual(RichText.decode(RichText.encode(runs)), runs)
    }

    func testPlainTextSavesNothing() {
        XCTAssertTrue(RichText.runs(in: RichText.attributed("just words", runs: [])).isEmpty)
        XCTAssertNil(RichText.encode([]))
    }

    /// Two touching runs in the same style are one run.
    func testAdjacentRunsMerge() {
        let text = RichText.attributed("abcdef", runs: [StyleRun(start: 0, length: 3, bold: true), StyleRun(start: 3, length: 3, bold: true)])
        XCTAssertEqual(RichText.runs(in: text), [StyleRun(start: 0, length: 6, bold: true)])
    }

    /// A run left over from a longer version of the text is clipped, not a crash.
    func testStaleRunsAreClipped() {
        let text = RichText.attributed("short", runs: [StyleRun(start: 3, length: 50, bold: true)])
        XCTAssertEqual(RichText.runs(in: text), [StyleRun(start: 3, length: 2, bold: true)])
    }
}

final class ListStyleTests: XCTestCase {

    private func applied(_ style: ListKind, _ lines: [String]) -> [String] {
        zip(lines, ListContinuation.apply(style, to: lines)).map { line, edit in
            edit.with + String(line.utf16.dropFirst(edit.replace))!
        }
    }

    func testNumbersSelectedLinesSkippingBlanks() {
        XCTAssertEqual(applied(.numbered, ["Pending", "", "Done"]), ["1. Pending", "", "2. Done"])
        XCTAssertEqual(applied(.roman, ["a", "b", "c", "d"]), ["i. a", "ii. b", "iii. c", "iv. d"])
        XCTAssertEqual(applied(.bulleted, ["a", "  b"]), ["• a", "  • b"])
    }

    /// Switching style replaces the old markers instead of stacking them.
    func testRestylingReplacesMarkers() {
        XCTAssertEqual(applied(.numbered, ["i. a", "ii. b"]), ["1. a", "2. b"])
        XCTAssertEqual(applied(.dashed, ["1. a", "• b", "plain"]), ["- a", "- b", "- plain"])
    }

    /// Applying the style a list already has takes it off.
    func testApplyingTheSameStyleRemovesIt() {
        XCTAssertEqual(applied(.numbered, ["1. a", "2. b"]), ["a", "b"])
        XCTAssertEqual(applied(.bulleted, ["• a", "* b"]), ["a", "b"])
    }

    func testABlankLineStartsAList() {
        XCTAssertEqual(applied(.numbered, [""]), ["1. "])
        XCTAssertEqual(applied(.roman, ["  "]), ["  i. "])
    }
}

final class RenumberTests: XCTestCase {

    private func renumbered(_ lines: [String]) -> [String] {
        var out = lines
        for e in ListContinuation.renumber(lines) {
            var u = Array(out[e.line].utf16)
            u.replaceSubrange(e.offset..<(e.offset + e.length), with: Array(e.with.utf16))
            out[e.line] = String(decoding: u, as: UTF16.self)
        }
        return out
    }

    /// The bug: cutting item v left iv, vi.
    func testCuttingAnItemClosesTheGap() {
        XCTAssertEqual(renumbered(["i. a", "ii. b", "iii. c", "iv. d", "vi. f"]),
                       ["i. a", "ii. b", "iii. c", "iv. d", "v. f"])
        XCTAssertEqual(renumbered(["1. a", "3. c", "4. d"]), ["1. a", "2. c", "3. d"])
    }

    /// Each section keeps its own count; blank and plain lines end a run.
    func testSeparateListsCountSeparately() {
        let lines = ["Pending ->", "i. a", "iii. c", "", "In Progress ->", "i. x", "iii. z"]
        XCTAssertEqual(renumbered(lines), ["Pending ->", "i. a", "ii. c", "", "In Progress ->", "i. x", "ii. z"])
    }

    /// A run counts on from wherever it starts, keeps its style, and leaves
    /// nested items and other kinds of list alone.
    func testRunsKeepTheirStartStyleAndNesting() {
        XCTAssertEqual(renumbered(["5) a", "9) b"]), ["5) a", "6) b"])
        XCTAssertEqual(renumbered(["I. a", "III. b"]), ["I. a", "II. b"])
        XCTAssertEqual(renumbered(["1. a", "   i. sub", "   iii. sub", "2. b"]), ["1. a", "   i. sub", "   ii. sub", "2. b"])
        XCTAssertEqual(renumbered(["1. a", "• b", "1. c"]), ["1. a", "• b", "1. c"])
        // A sub-list sits inside the outer list without breaking its count.
        XCTAssertEqual(renumbered(["1. a", "   i. sub", "3. b"]), ["1. a", "   i. sub", "2. b"])
        XCTAssertEqual(renumbered(["1. a", "   - sub", "3. b"]), ["1. a", "   - sub", "2. b"])
    }

    func testCorrectListsAreLeftAlone() {
        XCTAssertTrue(ListContinuation.renumber(["1. a", "2. b", "", "i. x", "ii. y", "- z"]).isEmpty)
        XCTAssertTrue(ListContinuation.renumber(["1.5 GB", "3.5 GB"]).isEmpty)
    }
}

final class LinkTests: XCTestCase {

    /// The case from the task list: the URL is the link, the " -> title" isn't.
    func testFindsTheURLAndStopsAtTheSpace() {
        let line = "i. https://openproject.livekeeping.com/projects/pro-slash-pro-plus/work_packages/12421/activity -> New Quotation Screen"
        let links = RichText.links(in: line)
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual((line as NSString).substring(with: links[0].range),
                       "https://openproject.livekeeping.com/projects/pro-slash-pro-plus/work_packages/12421/activity")
        XCTAssertEqual(links[0].url.host, "openproject.livekeeping.com")
    }

    func testFindsEveryLinkAndBareDomains() {
        let text = "Figma: https://www.figma.com/design/abc\nKibana: kibana.livekeeping.com/app"
        let urls = RichText.links(in: text).map(\.url.host)
        XCTAssertEqual(urls, ["www.figma.com", "kibana.livekeeping.com"])
    }

    /// Only web links: an email address or plain prose isn't a link.
    func testIgnoresProseAndEmail() {
        XCTAssertTrue(RichText.links(in: "Remote Config -> d8935b4b4c2fbc9").isEmpty)
        XCTAssertTrue(RichText.links(in: "mail priya@kiteworks.in about it").isEmpty)
    }
}
