#!/usr/bin/env bash
# Builds build/SnowDesktop.app
#
#   ./build.sh          build the app (this Mac's architecture)
#   ./build.sh dmg      universal build + build/SnowDesktop-<version>.dmg
#
# Optional signing/notarization for sharing (paid Apple Developer account):
#   export DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"
#   export NOTARY_PROFILE=snowdesktop   # from: xcrun notarytool store-credentials snowdesktop ...
set -euo pipefail
cd "$(dirname "$0")"

APP=SnowDesktop
BUNDLE="build/$APP.app"
CMD="${1:-}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"

ARCH_FLAGS=()
[[ "$CMD" == "dmg" ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)

echo "Building for production..."
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/$APP"

# Assemble the .app bundle
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN" "$BUNDLE/Contents/MacOS/$APP"
cp Resources/Info.plist "$BUNDLE/Contents/Info.plist"

# App icon: Resources/AppIcon.png → AppIcon.icns
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

# Sign
if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$BUNDLE"
else
  codesign --force --sign - "$BUNDLE"
fi
touch "$BUNDLE"   # nudge Finder to refresh its cached icon

if [[ "$CMD" == "dmg" ]]; then
  DMG="build/$APP-$VERSION.dmg"
  STAGE="build/dmg-stage"
  rm -rf "$STAGE" "$DMG"
  mkdir -p "$STAGE"
  cp -R "$BUNDLE" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  # hdiutil occasionally fails with "Resource busy" (notably on CI runners), so retry.
  for attempt in 1 2 3 4 5; do
    hdiutil create -volname "$APP" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null && break
    [[ "$attempt" == 5 ]] && { echo "hdiutil create failed" >&2; exit 1; }
    sleep 3
  done
  rm -rf "$STAGE"
  if [[ -n "${DEVELOPER_ID:-}" ]]; then
    codesign --force --timestamp --sign "$DEVELOPER_ID" "$DMG"
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
      echo "Notarizing..."
      xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
      xcrun stapler staple "$DMG"
    fi
  fi
  echo "Built $DMG ($(lipo -archs "$BUNDLE/Contents/MacOS/$APP"))"
  echo "Open:    open $DMG"
  exit 0
fi

echo "Built $BUNDLE"
echo "Run:     open $BUNDLE"
echo "Install: cp -R $BUNDLE /Applications/"
