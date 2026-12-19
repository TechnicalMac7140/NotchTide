#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="NotchTide"
APP="$APP_NAME.app"

# The SwiftUI macros live in Xcode. The Command Line Tools alone cannot build
# the views, so use Xcode when it is installed.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

echo "> Compilation..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/$APP_NAME"

if [ ! -f "$BIN" ]; then
    echo "Erreur : binaire introuvable ($BIN)."
    exit 1
fi

echo "> Creation du bundle $APP..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/MediaRemote "$APP/Contents/Resources/MediaRemote"

if codesign --force --sign - "$APP" >/dev/null 2>&1; then
    echo "> Signature ad hoc appliquee."
else
    echo "> Signature ad hoc impossible (non bloquant)."
fi

echo ""
echo "OK : $APP est pret."
echo "Lancer : open \"$APP\""
