#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${VERSION:-2.0.0}"
APP_NAME="MonoPaste"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
DMG_NAME="${APP_NAME}-v${VERSION}-universal.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
RW_DMG="$DIST_DIR/${APP_NAME}-temp-rw.dmg"
STAGING_DIR="$DIST_DIR/dmg_staging"
BG_PNG="$DIST_DIR/dmg_bg.png"

if [[ ! -d "$APP_BUNDLE" ]]; then
  "$ROOT_DIR/scripts/build_app.sh"
fi

echo "==> Generating Retina DMG background..."
swift "$ROOT_DIR/scripts/generate_dmg_bg.swift" "$BG_PNG"

echo "==> Preparing DMG staging directory..."
rm -rf "$STAGING_DIR" "$DMG_PATH" "${DMG_PATH}.sha256" "$RW_DMG"
mkdir -p "$STAGING_DIR/.background"
cp -R "$APP_BUNDLE" "$STAGING_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGING_DIR/Applications"
cp "$BG_PNG" "$STAGING_DIR/.background/bg.png"

echo "==> Creating temporary read-write DMG..."
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDRW \
  -fs HFS+ \
  "$RW_DMG"

echo "==> Mounting DMG and arranging Finder layout via AppleScript..."
MOUNT_OUTPUT="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_DIR="$(echo "$MOUNT_OUTPUT" | grep -E '/Volumes/' | sed -E 's/.*(\/Volumes\/.*)/\1/' | head -n 1)"

if [[ -n "$MOUNT_DIR" && -d "$MOUNT_DIR" ]]; then
  VOL_NAME="$(basename "$MOUNT_DIR")"
  osascript <<EOF || echo "Note: Skipping Finder GUI layout in headless environment."
tell application "Finder"
  tell disk "$VOL_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 140, 800, 560}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 96
    set background picture of viewOptions to file ".background:bg.png"
    set position of item "${APP_NAME}.app" of container window to {165, 205}
    set position of item "Applications" of container window to {435, 205}
    close
    open
    update without registering applications
    delay 1
  end tell
end tell
EOF
  sync
  hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force
fi

echo "==> Converting to compressed UDZO DMG: $DMG_NAME..."
hdiutil convert "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -ov \
  -o "$DMG_PATH"

rm -rf "$STAGING_DIR" "$RW_DMG" "$BG_PNG"

echo "==> Generating SHA-256 checksum..."
(
  cd "$DIST_DIR"
  shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256"
)

echo "==> Release artifacts:"
ls -lh "$DMG_PATH" "${DMG_PATH}.sha256"
cat "${DMG_PATH}.sha256"
