# Releasing mdview

The package builds a plain executable. To ship it, you build a universal
release binary, put it in an `.app` bundle, sign it, and zip it.
(`scripts/bundle.sh` covers local use only. It builds for the current
architecture and signs ad hoc.)

## 1. Build a universal binary

```sh
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/mdview"
lipo -archs "$BIN"   # should print: x86_64 arm64
```

To build for the current machine's architecture only, use `swift build -c release`.
The binary is then at `.build/release/mdview`.

## 2. Create the app bundle

```sh
VERSION=1.0.0
APP=dist/mdview.app

rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/mdview"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP/Contents/Info.plist"
```

Change `CFBundleIdentifier` in `Resources/Info.plist` if you ship under your own
identifier.

## 3. Sign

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

## 4. Package

```sh
ditto -c -k --keepParent "$APP" "dist/mdview-$VERSION.zip"
```

## 5. Notarize (Developer ID builds only)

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

## 6. Publish

Tag the release and upload the zip, for example to GitHub:

```sh
git tag -a "v$VERSION" -m "mdview $VERSION"
git push origin "v$VERSION"
cp "dist/mdview-$VERSION.zip" dist/mdview.zip
gh release create "v$VERSION" "dist/mdview-$VERSION.zip" dist/mdview.zip \
  --title "mdview $VERSION" --generate-notes
```

The copy named `mdview.zip` is what the website's Download button links to,
through `releases/latest/download/mdview.zip`. Upload it with every release, or
the button breaks.

## Website

The download page is `docs/index.html`, a single static file. To publish it
with GitHub Pages, go to the repository's **Settings › Pages** and choose
**Deploy from a branch**, branch `main`, folder `/docs`. The page reads the
repository name from the `REPO` constant at the bottom of the file.

For what users do with the zip, see [Install](README.md#install) in the README.
