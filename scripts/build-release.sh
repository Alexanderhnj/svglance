#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/SVG Glance.xcodeproj"
SCHEME="SVGlance"
BUILD_DIR="${SVGLANCE_RELEASE_DIR:-/private/tmp/svglance-release}"
ARCHIVE_PATH="$BUILD_DIR/SVGlance.xcarchive"
APP_OUTPUT="$BUILD_DIR/SVGlance.app"

mkdir -p "$BUILD_DIR"

# Without a signing identity the app is signed for this Mac only. Give one to make a build for others.
SIGNING=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="${SVGLANCE_SIGNING_IDENTITY:--}")
if [[ -n "${SVGLANCE_SIGNING_IDENTITY:-}" ]]; then
  SIGNING+=(OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO)
else
  SIGNING+=(DEVELOPMENT_TEAM=)
fi

echo "Archiving $SCHEME..."
xcodebuild archive \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME" \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  "${SIGNING[@]}"

APP_IN_ARCHIVE="$ARCHIVE_PATH/Products/Applications/SVGlance.app"
if [[ ! -d "$APP_IN_ARCHIVE" ]]; then
  echo "Could not find archived app at: $APP_IN_ARCHIVE" >&2
  exit 1
fi

rm -rf "$APP_OUTPUT"
ditto "$APP_IN_ARCHIVE" "$APP_OUTPUT"
xattr -cr "$APP_OUTPUT"
while IFS= read -r item; do
  xattr -d com.apple.FinderInfo "$item" 2>/dev/null || true
  xattr -d "com.apple.fileprovider.fpfs#P" "$item" 2>/dev/null || true
done < <(find "$APP_OUTPUT" -print)

echo "Release app ready:"
echo "  $APP_OUTPUT"
echo
echo "Next: ./scripts/package-dmg.sh"
