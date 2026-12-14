#!/bin/zsh
# Explicit distribution step. Never used by local builds.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${TZ_NOTARY_PROFILE:?Set the notarytool Keychain profile}"
: "${TZ_SIGN_IDENTITY:?Set the Developer ID Application certificate name}"
[[ "$TZ_SIGN_IDENTITY" == "Developer ID Application:"* ]] || { echo "Developer ID Application required" >&2; exit 1; }
scripts/build_app.sh --distribution
APP="dist/distribution/Ondo.app"
ARCHIVE="dist/distribution/Ondo-${TZ_BUILD:-8}.zip"
ditto -c -k --keepParent "$APP" "$ARCHIVE"
xcrun notarytool submit "$ARCHIVE" --keychain-profile "$TZ_NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose "$APP"
ditto -c -k --keepParent "$APP" "$ARCHIVE"
echo "Ready for appcast generation: $ARCHIVE"
