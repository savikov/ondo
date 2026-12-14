#!/bin/zsh
# Checks that a changed build still satisfies the installed app's signing identity.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="dist/Ondo.app"
SIGN_IDENTITY="${TZ_SIGN_IDENTITY:-Apple Development}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/trackpadzones-signing.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
COPY="$WORK/Ondo.app"

codesign --verify --deep --strict "$APP"
REQUIREMENT="$(codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => //p')"
if [[ -z "$REQUIREMENT" || "$REQUIREMENT" == *cdhash* ]]; then
    echo "The app needs a persistent certificate identity, not an ad-hoc code hash." >&2
    exit 1
fi

cp -R "$APP" "$COPY"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$COPY/Contents/Info.plist")"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD.1" "$COPY/Contents/Info.plist"
codesign --force --deep --sign "$SIGN_IDENTITY" "$COPY"

NEXT_REQUIREMENT="$(codesign -d -r- "$COPY" 2>&1 | sed -n 's/^designated => //p')"
if [[ "$REQUIREMENT" != "$NEXT_REQUIREMENT" ]]; then
    echo "Signing identity changed between builds." >&2
    exit 1
fi
FIRST_HASH="$(codesign -dvvv "$APP" 2>&1 | sed -n 's/^CDHash=//p')"
NEXT_HASH="$(codesign -dvvv "$COPY" 2>&1 | sed -n 's/^CDHash=//p')"
if [[ -z "$FIRST_HASH" || "$FIRST_HASH" == "$NEXT_HASH" ]]; then
    echo "The test needs two distinct signed builds." >&2
    exit 1
fi

codesign --verify --deep --strict --test-requirement "=$REQUIREMENT" "$COPY"
codesign --verify --deep --strict --test-requirement "=$NEXT_REQUIREMENT" "$APP"
echo "Verified: different build hashes, identical signing identity, mutual requirement checks passed."
