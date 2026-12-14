#!/bin/zsh
# Builds Ondo.app (release) into ./dist with a persistent signing identity.
# Usage: scripts/build_app.sh [--run]
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="Ondo"
EXEC="TrackpadZones"
DEST="dist/$NAME.app"
ID="${TZ_BUNDLE_ID:-dev.trackpadzones.app}"
SIGN_IDENTITY="${TZ_SIGN_IDENTITY:-Apple Development}"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "Ad-hoc signing changes the app identity and resets privacy permissions. Use a code-signing certificate." >&2
    exit 1
fi

BUILD_FLAGS=(-c release)
SIGN_FLAGS=(--force --sign "$SIGN_IDENTITY")
if [[ "${1:-}" == "--distribution" ]]; then
    : "${TZ_FEED_URL:?Provide the HTTPS appcast URL}"
    : "${TZ_PUBLIC_KEY:?Provide the Sparkle EdDSA public key}"
    [[ "$TZ_FEED_URL" == https://* ]] || { echo "HTTPS required" >&2; exit 1; }
    scripts/prepare_sparkle.sh
    KIT="$PWD/.build/update-kit"
    BUILD_FLAGS+=(--scratch-path "$PWD/.build/distribution" -Xswiftc -F -Xswiftc "$KIT"
                  -Xlinker -F -Xlinker "$KIT" -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
    SIGN_FLAGS+=(--options runtime)
    if [[ "$SIGN_IDENTITY" == "Developer ID Application:"* ]]; then SIGN_FLAGS+=(--timestamp); fi
    mkdir -p dist/distribution
    DEST="dist/distribution/$NAME.app"
fi
swift build "${BUILD_FLAGS[@]}"
BIN="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)/$EXEC"

mkdir -p dist
STAGING="$(mktemp -d "$PWD/dist/.trackpadzones.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
APP="$STAGING/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXEC"
cp Resources/Ondo.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>Ondo.icns</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleExecutable</key><string>$EXEC</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${TZ_VERSION:-0.6.0}</string>
  <key>CFBundleVersion</key><string>${TZ_BUILD:-8}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Ondo runs the AppleScript actions you configure.</string>
</dict>
</plist>
PLIST

if [[ "${1:-}" == "--distribution" ]]; then
    PLIST="$APP/Contents/Info.plist"
    plutil -insert SUFeedURL -string "$TZ_FEED_URL" "$PLIST"
    plutil -insert SUPublicEDKey -string "$TZ_PUBLIC_KEY" "$PLIST"
    plutil -insert SUEnableAutomaticChecks -bool NO "$PLIST"
    mkdir -p "$APP/Contents/Frameworks"
    cp "$KIT/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE"
    FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
    ditto "$KIT/Sparkle.framework" "$FRAMEWORK"
    for helper in Autoupdate Updater.app XPCServices/Downloader.xpc XPCServices/Installer.xpc; do
        codesign "${SIGN_FLAGS[@]}" "$FRAMEWORK/Versions/B/$helper"
    done
    codesign "${SIGN_FLAGS[@]}" "$FRAMEWORK"
    SIGN_FLAGS+=(--entitlements scripts/distribution.entitlements)
    otool -L "$APP/Contents/MacOS/$EXEC" | grep '@rpath/Sparkle.framework'
fi
codesign "${SIGN_FLAGS[@]}" --identifier "$ID" "$APP"
codesign --verify --deep --strict "$APP"

# Keep the installed bundle intact until the new one is completely signed and verified.
swift -e '
import Foundation
let files = FileManager.default
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
if files.fileExists(atPath: destination.path) {
    _ = try files.replaceItemAt(destination, withItemAt: source)
} else {
    try files.moveItem(at: source, to: destination)
}
' "$APP" "$PWD/$DEST"

codesign --verify --deep --strict "$DEST"
echo "Built $DEST (signed with $SIGN_IDENTITY)"
[[ "${1:-}" == "--run" ]] && open "$DEST"
exit 0
