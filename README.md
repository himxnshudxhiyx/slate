<p align="center">
  <img src="docs/icon.png" width="120" alt="Slate app icon">
</p>

<h1 align="center">Slate</h1>

<p align="center">
  A warm, quiet notes app for macOS and Windows.
</p>

<p align="center">
  <img alt="macOS" src="https://img.shields.io/badge/macOS-14%2B-black">
  <img alt="Windows" src="https://img.shields.io/badge/Windows-10%2B-0078d4">
  <img alt="swift" src="https://img.shields.io/badge/Swift-6-orange">
  <img alt="rust" src="https://img.shields.io/badge/Rust-Tauri%202-b7410e">
  <img alt="tests" src="https://img.shields.io/badge/tests-29%20passing-brightgreen">
</p>

No account, no network, no sync: your notes stay on your computer.

- **macOS**: SwiftUI and SwiftData, no dependencies.
- **Windows**: a Rust ([Tauri 2](https://tauri.app)) app with the same design,
  built on a Mac and cross-compiled.

---

## What it does

- **Notes** with a title and a rich-text body, in folders: Meetings, Personal,
  and any you add (folder menu → New folder).
- **Formatting**: bold, italic, underline, strikethrough, five text colours and
  five highlighters, all readable in light and dark.
- **Lists** the Apple Notes way: type `1.`, `i.`, `-` or `•` and Return carries
  on the list; Return on an empty item ends it. Numbers renumber themselves
  when you cut an item (Mac).
- **Links** in a note are underlined and open in your browser (Mac).
- **Pin** the notes you come back to; they stay at the top.
- **Right-click** a note (two-finger tap on a trackpad) to pin or delete it.
- **Search** titles and bodies from the field above the list.
- **System, light or dark**: the switch in the header. System is the default,
  and changing theme crossfades the window.
- **Share** a note from the editor: Copy, Mail, Messages and the rest of the
  share menu (Mac); Copy (Windows).
- **Animated**: buttons respond to hover and press, notes crossfade as you
  switch, the list slides as notes move, menus and toasts spring in.
- **Liquid Glass** header controls and menus on macOS 26+ (frosted material on
  older macOS and on Windows).
- **Two layouts** (View → Layout, Mac): the notes list beside the editor, or a
  folder sidebar as well. A narrow window shows one pane at a time.
- The window opens with nothing focused, and double-clicking the top strip
  zooms the window like a title bar (Mac).

## Shortcuts

| Mac | Windows | |
|---|---|---|
| `⌘N` | `Ctrl+N` | New note |
| `⌘K` | `Ctrl+K` | Search |
| `Esc` | `Esc` | Clear search / close a menu |
| `⌘B` `⌘I` `⌘U` | `Ctrl+B` `Ctrl+I` `Ctrl+U` | Bold, italic, underline |
| `⇧⌘X` | `Ctrl+Shift+X` | Strikethrough |
| `⇧⌘H` | `Ctrl+Shift+H` | Highlight |
| `⇧⌘7` `⇧⌘8` `⇧⌘9` | `Ctrl+Shift+7` `8` `9` | Bulleted, dashed, numbered list |
| `⌃⌘S` `⌃⌘L` `⌃⌘D` | | System, light, dark appearance |

---

## Your data

**Mac**: `~/Library/Application Support/Slate/Slate.store`, a local SwiftData
store. Slate copies it to `Backups/` **on every launch** and keeps the seven
most recent. Typing is saved once you pause, and always before you switch
notes, delete one or quit.

The store still defines the task models from Slate's earlier life as a task
manager. They're unused, but removing an entity once made SwiftData's
migration drop every row, notes included, so they stay. Your old tasks are
still in the store, untouched.

**Windows**: `%APPDATA%\com.himanshu.slate\notes.json`, written through a
temp file so a crash can't leave half a file, with a copy in `Backups\` on
every launch (seven kept).

The two apps keep separate notes; there's no sync between them.

---

## Build from source

### macOS

```sh
./build.sh                        # → build/Slate.app
./build.sh --install              # → /Applications/Slate.app
./build.sh --clean --dmg          # → dist/Slate-<version>.dmg and .zip

swift test                        # 29 tests
```

Requires Xcode 16+ / Swift 6. Liquid Glass needs the macOS 26 SDK; the app
itself runs on macOS 14+.

### Windows (built on a Mac)

```sh
# once
curl https://sh.rustup.rs -sSf | sh
rustup target add x86_64-pc-windows-msvc
brew install llvm lld nsis
cargo install --locked cargo-xwin tauri-cli

./windows/build.sh                # → dist/Slate-<version>-setup.exe
node windows/ui/lists.test.js     # list logic
```

The first build downloads the Windows SDK headers. The installer isn't
code-signed, so Windows SmartScreen asks once: **More info → Run anyway**.
It needs WebView2, which Windows 11 has and the installer fetches on
Windows 10.

---

## Layout

```
Sources/Slate/                    the Mac app
  SlateApp.swift                  app entry, menu commands, save on quit
  Models/                         Note (+ the dormant task models)
  Store/
    SlateState.swift              what the window shows: folder, note, search
    DataController.swift          the SwiftData container + launch backups
    RichText.swift                formatting saved as style runs beside plain text
    ListContinuation.swift        list markers, Return and renumbering
  Support/                        design tokens, typography, appearance + theme switch
  Views/
    RootView.swift                header, panes, folder menu, toast, title-bar strip
    NotesViews.swift              folder sidebar, notes list + search, editor
    BodyEditor.swift              the note body (NSTextView) and format bar
    Components.swift              button styles, glass
    ShareButton.swift             share menu with Copy
Resources/Fonts/                  Figtree, Caprasimo + their OFL licences
tools/MakeIcon.swift              draws the app icon, also docs/icon.png

windows/                          the Windows app
  build.sh                        cross-compiles the installer
  src-tauri/                      Rust: window, load/save, launch backups
  ui/                             index.html, style.css, app.js, lists.js, fonts
```

**Colours and fonts come from the Organic design system.** `Tok` in
`Support/Tokens.swift` mirrors its `styles.css`, light and dark, and
`windows/ui/style.css` uses the same values. Use the tokens, not literals. On
the Mac, text goes through `Font.app(size, weight)` (Figtree, one file per
weight, so the weight picks the face) and headings through
`Font.heading(size)` (Caprasimo).

---

## Third-party

[Figtree](https://github.com/erikdkennedy/figtree) and
[Caprasimo](https://github.com/docrepair-fonts/caprasimo-fonts), both under the
SIL Open Font License 1.1; the licences ship in `Resources/Fonts/`,
`windows/ui/fonts/` and inside both apps. The Windows app is built with
[Tauri](https://tauri.app) (MIT / Apache-2.0).

## Licence

Not yet chosen. Add one before sharing this publicly.
