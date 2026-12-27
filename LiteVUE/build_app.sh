#!/bin/bash
# Builds dist/LiteVUE.app and a zip of it to share.
#
#   ./LiteVUE/build_app.sh
#
# Every .swift file under Sources/ is compiled: add a file, no script edit needed.
# Optional environment overrides:
#   LITEVUE_ARCHS="arm64 x86_64"   architectures (default both = universal: Apple Silicon + Intel)
#   LITEVUE_SIGN_IDENTITY="-"      "-" = ad-hoc (testers must bypass Gatekeeper once);
#                                  "Developer ID Application: Name (TEAMID)" for a public release,
#                                  then run publication/scripts/notarize.sh
#   LITEVUE_DIST="dist/next"       another output folder, for example while dist/LiteVUE.app is open
#   LITEVUE_VERSION, LITEVUE_BUILD, LITEVUE_BUNDLE_ID, LITEVUE_COPYRIGHT_HOLDER
set -euo pipefail

WORKSPACE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$WORKSPACE/.." && pwd)"
CACHE_DIR="$ROOT/.cache/clang"
BUILD_DIR="$WORKSPACE/build"
APP_DIR="$BUILD_DIR/LiteVUE.app"
BIN_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"
DIST_DIR="${LITEVUE_DIST:-$ROOT/dist}"

# ---- Release metadata: the About box and Finder read these from Info.plist ----
VERSION="${LITEVUE_VERSION:-2.0.0-beta.1}"
BUILD_NUMBER="${LITEVUE_BUILD:-12}"
BUNDLE_ID="${LITEVUE_BUNDLE_ID:-io.github.kv3100123.litevue}"
MIN_MACOS="14.0"   # keep in step with the -target below; Sources use macOS 14 SwiftUI APIs
HOLDER="${LITEVUE_COPYRIGHT_HOLDER:-$(git -C "$ROOT" config user.name 2>/dev/null || echo "Peiliang Sun")}"
COPYRIGHT="Copyright © $(date +%Y) $HOLDER"
ARCHS="${LITEVUE_ARCHS:-arm64 x86_64}"
SIGN_IDENTITY="${LITEVUE_SIGN_IDENTITY:--}"

SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(find "$WORKSPACE/Sources" -name '*.swift' | sort)

rm -rf "$APP_DIR"
mkdir -p "$CACHE_DIR" "$BIN_DIR" "$RES_DIR" "$DIST_DIR"

echo "=== [1/5] Compiling ${#SOURCES[@]} Swift files for: $ARCHS (macOS $MIN_MACOS+) ==="
SLICES=()
for ARCH in $ARCHS; do
    OUT="$BUILD_DIR/LiteVUE-$ARCH"
    swiftc -module-cache-path "$CACHE_DIR" -O \
        -target "$ARCH-apple-macos$MIN_MACOS" \
        "${SOURCES[@]}" -o "$OUT"
    SLICES+=("$OUT")
done
lipo -create "${SLICES[@]}" -output "$BIN_DIR/LiteVUE"
chmod +x "$BIN_DIR/LiteVUE"

echo "=== [2/5] Writing Info.plist (v$VERSION build $BUILD_NUMBER, $BUNDLE_ID) ==="
cat << EOF > "$APP_DIR/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>LiteVUE</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleName</key>
    <string>LiteVUE</string>
    <key>CFBundleDisplayName</key>
    <string>LiteVUE</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MIN_MACOS</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>NSHumanReadableCopyright</key>
    <string>$COPYRIGHT</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>LiteVUE Concept Map</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Owner</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>$BUNDLE_ID.map</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Tufts VUE Concept Map</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>vue</string>
            </array>
        </dict>
    </array>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>$BUNDLE_ID.map</string>
            <key>UTTypeDescription</key>
            <string>LiteVUE Concept Map</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.json</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>lvue</string>
                </array>
            </dict>
        </dict>
    </array>
</dict>
</plist>
EOF
plutil -lint -s "$APP_DIR/Contents/Info.plist"

echo "=== [3/5] Copying resources ==="
# Own icon first (LiteVUE/Resources/AppIcon.icns); the Tufts VUE icon is a stand-in (see publication/LICENSING_AND_BRANDING.md)
if [ -f "$WORKSPACE/Resources/AppIcon.icns" ]; then
    cp "$WORKSPACE/Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"
elif [ -f "$ROOT/VUE2/src/MacOS/VUE.icns" ]; then
    cp "$ROOT/VUE2/src/MacOS/VUE.icns" "$RES_DIR/AppIcon.icns"
fi
cp "$ROOT/USER_GUIDE.md" "$RES_DIR/USER_GUIDE.md"
ditto "$WORKSPACE/Resources/litevue-map" "$RES_DIR/litevue-map"   # how AIs draw with the app (SKILL.md)
if [ -f "$ROOT/examples/LiteVUE_Showcase.lvue" ]; then
    cp "$ROOT/examples/LiteVUE_Showcase.lvue" "$RES_DIR/LiteVUE_Showcase.lvue"
fi

echo "=== [4/5] Code signing (identity: $SIGN_IDENTITY) ==="
xattr -cr "$APP_DIR"   # Finder/provenance metadata breaks signatures and adds __MACOSX noise to zips
if [ "$SIGN_IDENTITY" = "-" ]; then
    codesign --force --sign - "$APP_DIR"
else
    # Hardened runtime + secure timestamp: both required by Apple notarization
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_DIR"
fi
codesign --verify --strict "$APP_DIR"

echo "=== [5/6] Packaging ZIP ==="
rm -rf "$DIST_DIR/LiteVUE.app"
ditto "$APP_DIR" "$DIST_DIR/LiteVUE.app"
ZIP_PATH="$DIST_DIR/LiteVUE-$VERSION-macOS.zip"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$DIST_DIR/LiteVUE.app" "$ZIP_PATH"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$ZIP_PATH")" > "$(basename "$ZIP_PATH").sha256")

echo "=== [6/6] Packaging DMG (drag-to-Applications installer) ==="
DMG_PATH="$DIST_DIR/LiteVUE-$VERSION-macOS.dmg"
DMG_STAGE="$(mktemp -d)"
trap 'rm -rf "$DMG_STAGE"' EXIT
ditto "$DIST_DIR/LiteVUE.app" "$DMG_STAGE/LiteVUE.app"
ln -s /Applications "$DMG_STAGE/Applications"
rm -f "$DMG_PATH"
hdiutil create -volname "LiteVUE $VERSION" -srcfolder "$DMG_STAGE" -ov -format UDZO -imagekey zlib-level=9 "$DMG_PATH" >/dev/null
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_PATH")" > "$(basename "$DMG_PATH").sha256")

echo "=== Done ==="
echo "App:     $DIST_DIR/LiteVUE.app"
echo "ZIP:     $ZIP_PATH"
echo "DMG:     $DMG_PATH"
lipo -archs "$DIST_DIR/LiteVUE.app/Contents/MacOS/LiteVUE"
