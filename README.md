<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="mdview icon">
</p>

# mdview

A small, native Markdown viewer for macOS, written in SwiftUI.

Open a file or a whole folder of notes and read it as a clean, rendered
document. mdview re-renders whenever the file changes on disk, so you can keep
it next to your editor as a live preview. When you need a quick fix, switch
to the built-in source editor. Click a checkbox to tick off a to-do, and the
file is updated.

## Features

**Reading**

- Headings, paragraphs, **bold**, *italics*, ~~strikethrough~~, links and
  `inline code`
- Fenced code blocks, blockquotes, horizontal rules
- Ordered and unordered lists
- GitHub-style tables (with column alignment) and task lists
- Your choice of typeface and text size

**Editing**

- Edit the Markdown source in place (⌘E) and save with ⌘S
- Click a task list checkbox to check or uncheck it. The file is saved
  straight away.
- Asks before discarding unsaved changes

**Navigating**

- Open several files at once, each in its own tab
- Sidebar with every Markdown file in the opened folder and its subfolders
- Live reload whenever the file is saved, from any editor
- Open files with ⌘O, drag and drop, Finder's **Open With**, a double-click
  (once mdview is the default app) or the `mdview` command

## Install

### From a release

1. Download the latest `mdview-<version>.zip` from the Releases page and
   unzip it.
2. Move `mdview.app` to `/Applications`.

If the build isn't notarized, macOS blocks the first launch. Click **Done**,
then go to **System Settings › Privacy & Security** and click **Open Anyway**.
Or run:

```sh
xattr -dr com.apple.quarantine /Applications/mdview.app
```

### From source

You need macOS 14 (Sonoma) or later and a Swift 6 toolchain (Xcode 16 or
later, or the Command Line Tools).

```sh
git clone <repository-url> mdview
cd mdview
scripts/bundle.sh --install
```

This builds `mdview.app`, copies it to `~/Applications`, and makes it the
default app for Markdown files. It also installs the `mdview` command at
`/usr/local/bin/mdview`, which asks for your password through `sudo`. See
[What the install script does](#what-the-install-script-does) for details.

## Usage

```sh
mdview notes.md    # open a file
mdview ~/notes     # open a folder, starting with its README
```

Opening a file shows its folder in the sidebar. Opening a folder shows the
README, or failing that the first Markdown file.

Each file opens in its own tab. Opening a file that's already open switches to
its tab. Clicking a file in the sidebar shows it in the current tab. To open it
in a new tab instead, right-click it and choose **Open in New Tab**. You can
drag tabs out into their own windows, and merge them back with **Window ›
Merge All Windows**.

### Keyboard shortcuts

| Shortcut | Action |
| :-- | :-- |
| ⌘O | Open a file or folder in a new tab |
| ⌘T | Open a new, empty tab |
| ⌘W | Close the tab |
| ⌘R | Reload the file and the sidebar |
| ⌘E | Switch between the rendered view and the source editor |
| ⌘S | Save |
| ⌘+ / ⌘− | Make text bigger / smaller |
| ⌘0 | Reset the text size |

Typeface and text size are also in the **View** menu and the toolbar's
**Text** button.

### Editing

Press ⌘E, or click the pencil button in the toolbar, to edit the Markdown
source. Press ⌘E again to go back to the rendered view, which then shows your
changes, even before you save. While there are unsaved changes, the window's
subtitle says **Edited**. If you switch files, reload or quit with unsaved
changes, or close its tab, mdview asks whether to save them.

If another app changes the file while you have unsaved edits, mdview keeps
your version.

### Task lists

In the rendered view, click the checkbox next to a `- [ ]` item to check it,
or next to a `- [x]` item to uncheck it. mdview saves the file straight away.
If you already have unsaved edits in the source editor, the click is kept
with them instead, and saved when you press ⌘S.

## Markdown support

mdview has its own small parser rather than a full CommonMark implementation.
It covers everyday notes and READMEs. These aren't supported yet:

- Nested lists. Indented items are shown at the top level.
- Images. Only the alt text is shown.
- Raw HTML, which is shown as text
- Setext headings (text underlined with `===` or `---`), indented code
  blocks and footnotes

## Development

```sh
swift build                   # debug build
swift run mdview sample.md    # run it, optionally with a file or folder
```

You can also open `Package.swift` in Xcode and run the `mdview` scheme.

`swift run` starts the bare executable, so there's no Dock icon and Finder
doesn't know about the app. Use `scripts/bundle.sh` to get a real app
bundle. Without `--install` it only builds `build/mdview.app`.

| Path | What it is |
| :-- | :-- |
| `Sources/mdview/` | The app. `MarkdownParser.swift` turns text into blocks, and `MarkdownView.swift` renders them. |
| `Resources/Info.plist` | Bundle identifier and the Markdown document types |
| `scripts/bundle.sh` | Builds, and optionally installs, the app bundle |
| `scripts/make-icon.swift` | Draws the app icon and writes `Resources/AppIcon.icns` |
| `scripts/set-default.swift` | Makes mdview the default app for Markdown files |
| `scripts/mdview` | The command-line launcher |
| `sample.md` | A document for trying out the renderer |

### What the install script does

`scripts/bundle.sh --install`:

1. Builds a release binary for this machine's architecture and puts it in
   `build/mdview.app`, with `Resources/Info.plist` and the icon
2. Signs the app ad hoc, so Gatekeeper lets a locally built app run
3. Copies it to `~/Applications` and registers it with Launch Services
4. Makes it the default app for `.md`, `.markdown`, `.mdown` and `.mkd`
   files. If another app takes over later, run
   `swift scripts/set-default.swift` again.
5. Installs `scripts/mdview` as `/usr/local/bin/mdview`

## Releasing

To publish a signed, notarized universal build, see [RELEASING.md](RELEASING.md).
