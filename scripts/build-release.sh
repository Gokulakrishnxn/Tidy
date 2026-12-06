#!/bin/bash
# Builds an optimized Release copy of Tidy and packages it as a drag-to-install DMG.
#   ./scripts/build-release.sh
# Output: dist/Tidy.app, dist/Tidy-<version>.dmg and dist/Tidy.dmg
# Upload both DMGs to each release: the website's download button links to
# releases/latest/download/Tidy.dmg, which only works if that exact name exists.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
BUILD="$ROOT/build/release"
DIST="$ROOT/dist"

command -v xcodegen >/dev/null || { echo "xcodegen is required: brew install xcodegen"; exit 1; }

echo "› Generating Xcode project"
xcodegen generate --quiet

echo "› Building Release"
xcodebuild -project Tidy.xcodeproj -scheme Tidy -configuration Release \
  -derivedDataPath "$BUILD" -destination "generic/platform=macOS" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  clean build -quiet

APP="$BUILD/Build/Products/Release/Tidy.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")

rm -rf "$DIST" && mkdir -p "$DIST"
ditto "$APP" "$DIST/Tidy.app"

echo "› Verifying signature"
codesign --verify --deep --strict "$DIST/Tidy.app"

echo "› Creating DMG"
STAGE="$(mktemp -d)"
ditto "$APP" "$STAGE/Tidy.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Tidy $VERSION" -srcfolder "$STAGE" -ov -format UDZO \
  "$DIST/Tidy-$VERSION.dmg" >/dev/null
rm -rf "$STAGE"
cp "$DIST/Tidy-$VERSION.dmg" "$DIST/Tidy.dmg"

echo "✓ Done"
echo "  App: $DIST/Tidy.app"
echo "  DMG: $DIST/Tidy-$VERSION.dmg (+ Tidy.dmg for the website's download link)"
