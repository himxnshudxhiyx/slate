<p align="center">
  <img src="docs/icon.png" width="120" alt="Slate app icon">
</p>

<h1 align="center">Slate</h1>

<p align="center">
  A macOS task manager for one developer working on one project.
</p>

<p align="center">
  <img alt="platform" src="https://img.shields.io/badge/macOS-14%2B-black">
  <img alt="swift" src="https://img.shields.io/badge/Swift-6-orange">
  <img alt="tests" src="https://img.shields.io/badge/tests-83%20passing-brightgreen">
</p>

No workspaces to switch, no projects to pick, no assignee dropdown you fill in
for yourself. Just your day — plus an OpenProject connection for the work that
lives in your company's tracker.

Built with SwiftUI and SwiftData. No dependencies. Everything stays on your Mac.

---

## Install

Download the latest `.dmg` from [Releases](../../releases), open it, and drag
**Slate** to Applications.

**The first launch needs one extra step.** The app is ad-hoc signed, not signed
with an Apple Developer ID, so macOS will say it "cannot be opened because the
developer cannot be verified". That's Gatekeeper's expected response to any app
that hasn't been notarised — not a sign anything is wrong with the download.

Right-click **Slate.app** → **Open** → **Open**. You only do this once.

If macOS refuses outright, clear the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Slate.app
```

Requires macOS 14 or later.

---

## What it does

### Today — `⌘1`
In Progress, Today, Blocked and Completed today, plus a "pull from backlog"
strip that surfaces your highest-priority unstarted work.

### Quick capture — `⌃⌥Space`
A floating bar from any app. Type a line, hit enter, back to work. It parses as
you type:

| Token | Meaning | Example |
|---|---|---|
| `#tag` | tag (`#412` stays literal — PR numbers aren't tags) | `#auth` |
| `!p1`–`!p4` | priority (`!urgent`, `!high`, `!medium`, `!low` too) | `!p1` |
| `>status` | today / doing / blocked / backlog / done | `>today` |
| `@when` | due date — `today`, `tomorrow`, `fri`, `+3`, `2026-09-20` | `@tomorrow` |
| `~time` | estimate | `~90m`, `~2h` |
| `+who` | assignee | `+priya` |
| `*name` | sprint | `*sprint-12` |

```
Fix token refresh loop on session expiry #auth !p1 ~90m +priya *sprint-12
```

### Board — `⌘2`
Backlog → Today → In Progress → Blocked → Done, with drag between and within
columns.

### Calendar — `⌘3`
Your tasks on a month grid by due date. Drag to reschedule, drag from the
**No date** strip to schedule, or hover a day and press **+** to add one there.
Tags carry a stable colour; overdue is red.

### Sprints — `⌘5`
Cycles with a goal, dates, days remaining and completion. Pull work in from the
backlog. A sprint page shows only what's in that sprint.

### Team — `⌘6`
Add teammates, assign work, see what each person is carrying. Removing someone
never deletes their tasks — they fall back to Unassigned.

### Standup — `⌘8`
Builds "yesterday / today / blockers" from what you actually finished, using
completions from your last active day. One click copies it for Slack.

### Notes — `⌘9`
Like Apple Notes: the first line *is* the title, and `#hashtags` anywhere in the
text become tags. Pin, search, and every note takes a colour from its first tag.

### OpenProject — `⌘0`
Connect to your instance and give Slate one work package ID. It shows
**Structure** (what sits underneath — sub-items, their bugs, anything linked)
and a **Board** of all of that grouped by status. Tapping something with items
below it drills in; tapping a leaf opens its details, where you can change
status and write it back.

Your API key is verified against `users/me` before being written to the **macOS
Keychain**. It is never stored in UserDefaults or in this repo, and is only ever
sent to your own server.

### Everywhere
Subtasks, notes, tags, due dates, estimates, search, Light/Dark/System
appearance (`⌃⌘L` / `⌃⌘D`), and a menu bar popover for quick capture.

---

## Shortcuts

| | |
|---|---|
| `⌃⌥Space` | Quick capture (global, from any app) |
| `⌘1`–`⌘0` | Today / Board / Calendar / All Tasks / Sprints / Team / Archive / Standup / Notes / Project |
| `⌘I` | Edit the selected task |
| `⌘⇧N` | Quick capture from within the app |

---

## Your data

`~/Library/Application Support/Slate/Slate.store` — a local SwiftData store.
Nothing leaves the machine.

Slate copies the store to `Backups/` **on every launch** and keeps the seven most
recent. That exists because SwiftData's lightweight migration once rewrote the
store in place and dropped every row when a model was removed, with nothing to
restore from. **Settings → Data → Reveal Backups in Finder.**

**Settings → Data → Backup** also has:

- **Export All Data…** — a readable JSON archive of tasks (with subtasks, tags,
  dates, status, priority), notes, sprints and people.
- **Import Data…** — *merges* rather than replaces. It never drops what's
  already there, and re-importing the same file adds nothing.

Relationships travel **by name**, not by identifier, so an archive restores into
a fresh database with assignees and sprints reconnected. Export occasionally —
it doesn't depend on SwiftData migrations behaving.

---

## Build from source

```sh
git clone <this repo>
cd Slate

./build.sh                        # → build/Slate.app
./build.sh --install              # → /Applications/Slate.app
./build.sh --clean --install      # wipe every artifact first
./build.sh --clean --dmg          # → dist/Slate-<version>.dmg and .zip

swift test                        # 83 tests
```

Requires Xcode 16+ / Swift 6.

`--clean` removes build output only. Your tasks live in Application Support and
are never touched by it. (`--reset-data` does erase them, and deliberately
refuses unless you also pass `--i-mean-it`.)

### The Keychain prompt when rebuilding

`build.sh` ad-hoc signs, and an ad-hoc signature changes on every build. macOS
ties Keychain access to the signature, so after each rebuild it asks again
before Slate can read the OpenProject token. Click **Always Allow**.

To stop it recurring, run `tools/setup-signing.sh` once — it creates a stable
self-signed identity in your login keychain, which `build.sh` then picks up
automatically.

---

## Layout

```
Sources/Slate/
  SlateApp.swift          app entry, menu bar scene, global commands
  Models/                 TaskItem, Subtask, Person, Sprint, Note
  Store/
    DataController.swift  the SwiftData container + launch backups
    TaskEngine.swift      every mutation — keeps status and ordering consistent
    QuickParse.swift      one typed line → a task
    StandupBuilder.swift  history → standup note
    Transfer.swift        JSON export / import
  OpenProject/
    OPClient.swift        API v3 client (Basic auth as `apikey`, optimistic locking)
    OPModels.swift        HAL+JSON decodables
    OPConnection.swift    server, key (Keychain), connection state
    OPStore.swift         one work package → its whole tree
  Support/                theme, typography, palette, formatters
  Views/                  one file per section
Tests/SlateTests/         83 tests
Resources/Fonts/          Poppins + its OFL licence
tools/
  MakeIcon.swift          draws the app icon — also the source of docs/icon.png
  setup-signing.sh        stable signing identity, to stop Keychain re-prompts
docs/icon.png             regenerate: swift tools/MakeIcon.swift <dir>
```

### Conventions worth knowing

**`TaskEngine` is the only thing that mutates tasks.** Rules like "moving to Done
stamps the completion date" live in one place rather than being re-implemented
in each view.

**Spacing comes from `Theme`, never a literal.** The scale is:

```swift
gutter      = 16   // pane edge → content
rowInset    =  8   // row edge → its text
textInset   = 24   // gutter + rowInset — where text actually starts
cardPadding =  9   // interior of a card
```

Headings use `textInset` so their text shares an origin with the row text
beneath them. Matching numbers isn't enough — that *relationship* is what makes
a column look aligned.

**Poppins is applied through `Font.app(size, weight)`.** It ships one file per
weight rather than as a variable font, so SwiftUI's `.weight()` would silently
do nothing — the weight has to select the face. Code and payload text stays
monospaced; Poppins has no mono face.

**Don't reintroduce a live clock.** `TimelineView(.periodic(from: .now, …))`
re-evaluates `.now` on every body pass, so each render creates a new schedule
and triggers another. In a MenuBarExtra label that loop pinned a core at 100%
and reached 12.8 GB before it was caught.

---

## Third-party

[Poppins](https://fonts.google.com/specimen/Poppins) by the Poppins Project
Authors, under the SIL Open Font License 1.1. The licence ships with the fonts
at `Resources/Fonts/OFL.txt` and inside the app bundle.

## Licence

Not yet chosen — add one before sharing this publicly.
