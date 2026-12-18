#!/usr/bin/env bash
# Builds build/VoltKnock.app using only the Xcode Command Line Tools (no Xcode project needed).
#
#   scripts/build-app.sh                 build for this Mac's architecture
#   UNIVERSAL=1 scripts/build-app.sh     build for Apple Silicon and Intel
#   BUNDLE_ID=org.example.VoltKnock scripts/build-app.sh
set -euo pipefail

cd "$(dirname "$0")/.."
NAME="VoltKnock"
VERSION="$(cat VERSION)"
BUNDLE_ID="${BUNDLE_ID:-dev.voltknock.VoltKnock}"
MIN_OS="13.0"
APP="build/$NAME.app"

rm -rf "$APP" build/slices
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/slices

if [ "${UNIVERSAL:-0}" = "1" ]; then ARCHS="arm64 x86_64"; else ARCHS="$(uname -m)"; fi
for arch in $ARCHS; do
  echo "Compiling for $arch..."
  swiftc -O -target "$arch-apple-macosx$MIN_OS" Sources/$NAME/*.swift -o "build/slices/$NAME-$arch"
done
lipo -create build/slices/* -output "$APP/Contents/MacOS/$NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough to run locally and to register as a login item.
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP ($ARCHS)"
