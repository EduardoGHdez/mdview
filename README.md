# mdview

A small, native Markdown viewer for macOS, written in SwiftUI.

- Headings, paragraphs, emphasis, links, inline code and fenced code blocks
- Lists, blockquotes, horizontal rules
- GitHub-style tables and task lists; click a checkbox to tick it off in the file
- Sidebar with every Markdown file in the opened folder
- Live reload whenever the file is saved
- Edit mode for changing the Markdown source (⌘E to toggle, ⌘S to save)
- Adjustable font and text size (View menu or the toolbar; ⌘+, ⌘−, ⌘0)
- Open with ⌘O, drag and drop, Finder's **Open With**, or the `mdview` command

## Requirements

- macOS 14 (Sonoma) or later
- Swift 6 toolchain (Xcode 16 or later, or the Command Line Tools)

## Build and run

```sh
# Debug build
swift build

# Run, optionally passing a file or folder to open
swift run mdview sample.md
swift run mdview ~/notes
```

You can also open `Package.swift` in Xcode and run the `mdview` scheme.

`swift run` starts the bare executable, so there's no Dock icon and Finder
doesn't know about the app. To use mdview like any other app, install the bundle.

## Install locally

```sh
scripts/bundle.sh --install
```

This builds `build/mdview.app` (a release build for this machine's
architecture), gives it an ad-hoc signature, and copies it to `~/Applications`.
It then registers the app with Launch Services, makes it the default app for
Markdown files, and installs a command-line
launcher at `/usr/local/bin/mdview`, which asks for your password through `sudo`.
Run `scripts/bundle.sh` without `--install` to build the bundle only.

After installing:

- `mdview file.md` or `mdview ~/notes` opens the app, the same as
  `open -a mdview file.md`. The launcher is `scripts/mdview`.
- Double-clicking any `.md`, `.markdown`, `.mdown` or `.mkd` file in Finder
  opens it in mdview. If another app later takes over, run
  `swift scripts/set-default.swift` again.

mdview uses a single window, so opening another file while it's running shows
that file in the existing window.

The bundle's `Info.plist` lives in `Resources/Info.plist`. It declares the
Markdown document types and the bundle identifier. If there's a
`Resources/AppIcon.icns`, the script copies it into the bundle.

## Release

The package builds a plain executable. To ship it, you build a universal
release binary, put it in an `.app` bundle, sign it, and zip it.
(`scripts/bundle.sh` covers local use only. It builds for the current
architecture and signs ad hoc.)

### 1. Build a universal binary

```sh
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/mdview"
lipo -archs "$BIN"   # should print: x86_64 arm64
```

To build for the current machine's architecture only, use `swift build -c release`.
The binary is then at `.build/release/mdview`.

### 2. Create the app bundle

```sh
VERSION=1.0.0
APP=dist/mdview.app

rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/mdview"
cp Resources/Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP/Contents/Info.plist"
```

Change `CFBundleIdentifier` in `Resources/Info.plist` if you ship under your own
identifier.

### 3. Sign

For local use or sharing with people who don't mind a Gatekeeper warning, an
ad-hoc signature is enough:

```sh
codesign --force --sign - "$APP"
```

To distribute publicly, sign with a Developer ID certificate and the hardened
runtime:

```sh
codesign --force --options runtime --timestamp \
  --sign "Developer ID Application: Your Name (TEAMID)" "$APP"
codesign --verify --strict --verbose=2 "$APP"
```

### 4. Package

```sh
ditto -c -k --keepParent "$APP" "dist/mdview-$VERSION.zip"
```

### 5. Notarize (Developer ID builds only)

Store your credentials once:

```sh
xcrun notarytool store-credentials mdview-notary \
  --apple-id you@example.com --team-id TEAMID
```

Then submit the zip and staple the ticket to the app:

```sh
xcrun notarytool submit "dist/mdview-$VERSION.zip" \
  --keychain-profile mdview-notary --wait
xcrun stapler staple "$APP"

# Re-zip so the download contains the stapled app
ditto -c -k --keepParent "$APP" "dist/mdview-$VERSION.zip"
spctl --assess --type execute --verbose "$APP"
```

### 6. Publish

Tag the release and upload the zip, for example to GitHub:

```sh
git tag -a "v$VERSION" -m "mdview $VERSION"
git push origin "v$VERSION"
gh release create "v$VERSION" "dist/mdview-$VERSION.zip" \
  --title "mdview $VERSION" --generate-notes
```

## Installing

Unzip the file and move `mdview.app` to `/Applications`. If the build is
ad-hoc signed (not notarized), macOS will block the first launch. Right-click
the app and choose **Open**, or run:

```sh
xattr -dr com.apple.quarantine /Applications/mdview.app
```
