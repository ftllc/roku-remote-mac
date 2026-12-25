#!/bin/bash
# Builds a universal (arm64 + x86_64) Roku Remote.app, ad-hoc signs it, and packages it as a .dmg and a .zip in dist/.
# Runs on macOS (GitHub's macos runner): swift, codesign, hdiutil, iconutil, ditto.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-1}"
APP="dist/Roku Remote.app"
rm -rf dist && mkdir -p dist

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/RokuRemote"
lipo -info "$BIN"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/RokuRemote"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# App icon from the committed 1024px PNG
ICONSET="dist/AppIcon.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

# Ad-hoc signature (testing only; Developer ID + notarization come before a public release)
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --verbose=2 "$APP"

# .zip (ditto keeps the bundle intact) and .dmg with an Applications shortcut
ditto -c -k --keepParent "$APP" "dist/RokuRemote-$VERSION.zip"
STAGE="dist/dmg"; mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Roku Remote" -srcfolder "$STAGE" -ov -format UDZO "dist/RokuRemote-$VERSION.dmg"
rm -rf "$STAGE"
shasum -a 256 dist/*.dmg dist/*.zip | tee dist/SHA256SUMS.txt
