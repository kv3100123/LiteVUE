#!/bin/bash
# Notarizes and staples a Developer ID–signed dist/LiteVUE.app, then rebuilds the zip and checksum.
#
#   LITEVUE_SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" ./LiteVUE/build_app.sh
#   ./publication/scripts/notarize.sh <keychain-profile>
#
# One-time: xcrun notarytool store-credentials <keychain-profile> --apple-id <id> --team-id <TEAMID>
# See publication/SHARING_GUIDE.md §2.
set -euo pipefail

PROFILE="${1:?usage: notarize.sh <notarytool keychain profile>}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP="$ROOT/dist/LiteVUE.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ZIP="$ROOT/dist/LiteVUE-$VERSION-macOS.zip"

# Notarization rejects ad-hoc signatures and builds without the hardened runtime
if codesign -dv "$APP" 2>&1 | grep -q "Signature=adhoc"; then
    echo "error: $APP is ad-hoc signed. Rebuild with LITEVUE_SIGN_IDENTITY set to your Developer ID Application identity." >&2
    exit 1
fi
codesign -dv "$APP" 2>&1 | grep -q "flags=.*runtime" || { echo "error: hardened runtime missing; rebuild with build_app.sh" >&2; exit 1; }

echo "=== Submitting $(basename "$ZIP") to Apple (this can take a few minutes) ==="
SUBMIT_ZIP="$(mktemp -d)/LiteVUE-notarize.zip"
ditto -c -k --keepParent "$APP" "$SUBMIT_ZIP"
xcrun notarytool submit "$SUBMIT_ZIP" --keychain-profile "$PROFILE" --wait

echo "=== Stapling the ticket so the app verifies offline ==="
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"

echo "=== Rebuilding the zip with the stapled app ==="
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
(cd "$ROOT/dist" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")

spctl --assess --type execute -vv "$APP"
echo "Ready to upload: $ZIP"
