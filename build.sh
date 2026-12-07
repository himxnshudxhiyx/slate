#!/bin/bash
# Build Slate.app.
#
#   ./build.sh                      build into build/Slate.app
#   ./build.sh --install            also copy to /Applications
#   ./build.sh --clean --install    wipe every build artifact first, then do both
#   ./build.sh --dmg                also package dist/Slate-<version>.dmg + .zip
#   ./build.sh --reset-data         ALSO erase your notes and settings
#
# --clean removes build output only. Your notes live in
# ~/Library/Application Support/Slate/ and are never touched by it.
set -e
cd "$(dirname "$0")"

CONFIG=release
APP="build/Slate.app"
DATA="$HOME/Library/Application Support/Slate"
SUPPORT="$HOME/Library"

# The needle must be removed before searching: `$*` includes `$1`, so
# `[[ " $* " == *" $1 "* ]]` matched the needle against itself and reported
# every flag as present. That silently ran --reset-data on a plain build.
has() { local needle="$1"; shift; [[ " $* " == *" $needle "* ]]; }
CLEAN=$(has --clean "$@" && echo 1 || echo 0)
INSTALL=$(has --install "$@" && echo 1 || echo 0)
RESET=$(has --reset-data "$@" && echo 1 || echo 0)
DMG=$(has --dmg "$@" && echo 1 || echo 0)
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)

if [ "$RESET" = "1" ] && [ "$(has --i-mean-it "$@" && echo 1 || echo 0)" != "1" ]; then
    echo "✗ --reset-data erases your notes and settings."
    echo "  Re-run with --reset-data --i-mean-it if that is what you want."
    exit 1
fi

if [ "$RESET" = "1" ]; then
    # Destructive and deliberate: snapshot first so it stays recoverable.
    if [ -f "$DATA/Slate.store" ]; then
        STAMP=$(date +%Y-%m-%d-%H%M%S)
        mkdir -p "$DATA/Backups"
        for s in "" "-wal" "-shm"; do
            [ -f "$DATA/Slate.store$s" ] && cp "$DATA/Slate.store$s" "$DATA/Backups/pre-reset-$STAMP.store$s"
        done
        echo "▸ Backed up your data to Backups/pre-reset-$STAMP.store"
    fi
    rm -f "$DATA"/Slate.store "$DATA"/Slate.store-wal "$DATA"/Slate.store-shm
    defaults delete com.himanshu.slate 2>/dev/null || true
    echo "▸ Erased notes and settings"
fi

if [ "$CLEAN" = "1" ]; then
    echo "▸ Clearing build artifacts…"
    rm -rf .build build .swiftpm
    [ "$INSTALL" = "1" ] && rm -rf /Applications/Slate.app
    # Window/scroll state survives a reinstall and can look like a stale build.
    rm -rf "$SUPPORT/Saved Application State/com.himanshu.slate.savedState"
fi

echo "▸ Compiling…"
swift build -c "$CONFIG"

echo "▸ Rendering icon…"
rm -rf build/Slate.iconset
mkdir -p build
swift tools/MakeIcon.swift build/Slate.iconset >/dev/null
iconutil -c icns build/Slate.iconset -o build/Slate.icns
rm -rf build/Slate.iconset

echo "▸ Assembling bundle…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/Slate" "$APP/Contents/MacOS/Slate"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp build/Slate.icns "$APP/Contents/Resources/Slate.icns"
# Figtree and Caprasimo, registered via ATSApplicationFontsPath in Info.plist.
# The OFL texts travel with the fonts — the licence requires it.
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"

# A stable identity keeps the Keychain from re-prompting on every rebuild.
# See tools/setup-signing.sh; falls back to ad-hoc when it isn't set up.
IDENTITY="Slate Local Signing"
if security find-identity -v -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
    codesign --force --sign "$IDENTITY" "$APP" 2>/dev/null
else
    codesign --force --sign - "$APP" 2>/dev/null
fi

if [ "$DMG" = "1" ]; then
    echo "▸ Packaging v$VERSION…"
    mkdir -p dist
    rm -f "dist/Slate-$VERSION.dmg" "dist/Slate-$VERSION.zip"

    # Zip first: ditto preserves the bundle's symlinks and resource forks,
    # which a plain `zip` mangles and Gatekeeper then rejects.
    ditto -c -k --sequesterRsrc --keepParent "$APP" "dist/Slate-$VERSION.zip"

    STAGE=$(mktemp -d)
    cp -R "$APP" "$STAGE/Slate.app"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -quiet -volname "Slate $VERSION" -srcfolder "$STAGE" \
        -ov -format UDZO "dist/Slate-$VERSION.dmg"
    rm -rf "$STAGE"

    echo "▸ dist/Slate-$VERSION.dmg  ($(du -h "dist/Slate-$VERSION.dmg" | cut -f1))"
    echo "▸ dist/Slate-$VERSION.zip  ($(du -h "dist/Slate-$VERSION.zip" | cut -f1))"
fi

if [ "$INSTALL" = "1" ]; then
    rm -rf /Applications/Slate.app
    cp -R "$APP" /Applications/Slate.app
    # Finder and the Dock cache icons by path; nudge them to re-read this one.
    touch /Applications/Slate.app
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Slate.app
    # Leave exactly one copy on disk, so there's no doubt which one you launched.
    rm -rf "$APP" build/Slate.icns
    echo "▸ Installed to /Applications/Slate.app"
else
    echo "▸ Built $APP"
fi
