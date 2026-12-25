#!/bin/bash
# Build mac-reclaim.app from the SwiftPM package. build.sh stamps VERSION into the bundle.
#
#   ./build.sh              release build -> ./mac-reclaim.app
#   ./build.sh --install    also copy it to ~/Applications
#   ./build.sh --test       build and run the self-test
set -euo pipefail
cd "$(dirname "$0")"
source tools/sdk.sh                      # an SDK the command line tools can build SwiftUI with
source Vendor/ClaudeMacWidget/sign.sh    # app_sign, so macOS keeps the folder access it was given

case "${1:-}" in ""|--install|--test) ;; *) echo "build.sh: unknown option $1 (--install or --test)" >&2; exit 2 ;; esac

if [[ -x ../claude-mac-kit/scripts/kit-sync.sh ]]; then
    ../claude-mac-kit/scripts/kit-sync.sh --check "$(pwd)" >/dev/null ||
        echo "[build] WARN: Vendor differs from ../claude-mac-kit; run ../claude-mac-kit/scripts/kit-sync.sh"
fi

if [[ "${1:-}" == "--test" ]]; then
    swift build -c debug -q
    exec .build/debug/mac-reclaim --self-test
fi

APP="mac-reclaim.app"
VERSION="$(cat VERSION)"
swift build -c release -q
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp -f .build/release/mac-reclaim "$APP/Contents/MacOS/mac-reclaim"
cp -f Resources/Info.plist "$APP/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$VERSION" "$APP/Contents/Info.plist"
cp -f CHANGELOG.md "$APP/Contents/Resources/CHANGELOG.md"
rm -rf .build/AppIcon.iconset
"$APP/Contents/MacOS/mac-reclaim" --render-icon .build/AppIcon.iconset
iconutil -c icns -o "$APP/Contents/Resources/AppIcon.icns" .build/AppIcon.iconset
app_sign "$APP"
echo "[build] OK -> $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    rsync -a --delete "$APP/" "$HOME/Applications/$APP/"
    echo "[build] installed: $HOME/Applications/$APP"
fi
