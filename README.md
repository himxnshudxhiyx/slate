<p align="center">
  <img src="docs/icon.png" width="120" alt="Slate app icon">
</p>

<h1 align="center">Slate</h1>

<p align="center">
  A warm, quiet notes app for macOS.
</p>

<p align="center">
  <img alt="platform" src="https://img.shields.io/badge/macOS-14%2B-black">
  <img alt="swift" src="https://img.shields.io/badge/Swift-6-orange">
  <img alt="tests" src="https://img.shields.io/badge/tests-5%20passing-brightgreen">
</p>

Built with SwiftUI and SwiftData. No dependencies, no account, no network.
Everything stays on your Mac.

---

## What it does

- **Notes** with a title and a body, in folders: Meetings, Projects, Personal.
- **Pin** the ones you keep coming back to; they stay at the top.
- **Two layouts** (View → Layout): the notes list beside the editor, or a
  folder sidebar as well. A narrow window shows one pane at a time.
- **Pin or delete** from a note's right-click (two-finger tap) menu.
- **Search** titles and bodies from the field above the list (`⌘K`, `Esc` clears).
- **System, light or dark** — the switch in the header (System by default),
  or `⌃⌘S` / `⌃⌘L` / `⌃⌘D`.

## Shortcuts

| | |
|---|---|
| `⌘N` | New note |
| `⌘K` | Search |
| `Esc` | Clear search |

---

## Your data

`~/Library/Application Support/Slate/Slate.store`, a local SwiftData store.
Slate copies it to `Backups/` **on every launch** and keeps the seven most
recent.

The store still defines the task models from Slate's earlier life as a task
manager. They're unused, but removing an entity once made SwiftData's
migration drop every row, notes included, so they stay. Your old tasks are
still in the store, untouched.

---

## Build from source

```sh
./build.sh                        # → build/Slate.app
./build.sh --install              # → /Applications/Slate.app
./build.sh --clean --dmg          # → dist/Slate-<version>.dmg and .zip

swift test                        # 5 tests
```

Requires Xcode 16+ / Swift 6.

### Windows

`windows/` is Slate for Windows: a Rust ([Tauri 2](https://tauri.app)) shell
around a web UI in `windows/ui/` that ports this app's design, editor and
lists. It's built on a Mac, cross-compiled:

```sh
rustup target add x86_64-pc-windows-msvc
brew install llvm lld nsis
cargo install --locked cargo-xwin tauri-cli
./windows/build.sh                # → dist/Slate-<version>-setup.exe
node windows/ui/lists.test.js     # list logic
```

Notes are kept in `%APPDATA%\com.himanshu.slate\notes.json`, with a copy in
`Backups\` on every launch (seven kept). They're separate from the Mac app's
notes: there's no sync between the two.

---

## Layout

```
Sources/Slate/
  SlateApp.swift          app entry and menu commands
  Models/                 Note (+ the dormant task models)
  Store/
    SlateState.swift      what the window shows: folder, note, search
    DataController.swift  the SwiftData container + launch backups
  Support/                design tokens, typography, appearance
  Views/                  root, notes list + search, editor
Resources/Fonts/          Figtree, Caprasimo + their OFL licences
tools/MakeIcon.swift      draws the app icon — also the source of docs/icon.png
```

**Colours and fonts come from the Organic design system** — `Tok` in
`Support/Tokens.swift` mirrors its `styles.css`, light and dark. Use the tokens,
not literals. Text goes through `Font.app(size, weight)` (Figtree, one file per
weight, so the weight picks the face) and headings through `Font.heading(size)`
(Caprasimo).

---

## Third-party

[Figtree](https://github.com/erikdkennedy/figtree) and
[Caprasimo](https://github.com/docrepair-fonts/caprasimo-fonts), both under the
SIL Open Font License 1.1; the licences ship in `Resources/Fonts/` and inside
the app bundle.

## Licence

Not yet chosen — add one before sharing this publicly.
