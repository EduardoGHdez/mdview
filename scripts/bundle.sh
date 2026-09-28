#!/bin/sh
# Builds mdview.app. Pass --install to copy it into ~/Applications, register it with Finder
# and make it the default app for Markdown files.
set -eu
cd "$(dirname "$0")/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)/mdview"

app=build/mdview.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/mdview"
cp Resources/Info.plist "$app/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$app/Contents/Resources/"

# Ad-hoc signature so Gatekeeper lets a locally built app launch.
codesign --force --sign - "$app"
echo "Built $app"

if [ "${1:-}" = "--install" ]; then
    mkdir -p ~/Applications
    rm -rf ~/Applications/mdview.app
    cp -R "$app" ~/Applications/
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
        -f ~/Applications/mdview.app
    echo "Installed ~/Applications/mdview.app"

    swift scripts/set-default.swift

    # Replace any raw binary on the PATH with a launcher that goes through the app.
    sudo install -m 755 scripts/mdview /usr/local/bin/mdview
    echo "Installed /usr/local/bin/mdview launcher"
fi
