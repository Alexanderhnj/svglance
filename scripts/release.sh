#!/usr/bin/env bash
# Builds SVGlance for other people: signed, notarized by Apple, in a DMG, with the update feed.
#
#   NOTARY_PROFILE=<name> scripts/release.sh
#
# Everything ends up in dist/. Upload SVGlance.dmg, appcast.xml and SHA256SUMS.txt to the GitHub release.
#
# It needs:
#   - a "Developer ID Application" certificate in the keychain
#   - NOTARY_PROFILE, saved with `xcrun notarytool store-credentials`, or NOTARY_KEY_PATH, NOTARY_KEY_ID and
#     NOTARY_ISSUER_ID for an App Store Connect key
#   - the key that signs updates, in the keychain under the name "svglance", or in SPARKLE_PRIVATE_KEY
#
# SIGN=0 makes a build for this Mac only, without any of that. NOTARIZE=0 signs, but skips Apple.
set -euo pipefail
cd "$(dirname "$0")/.."

SIGN="${SIGN:-1}"
NOTARIZE="${NOTARIZE:-$SIGN}"
VERSION="$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml)"
TEAM="$(sed -n 's/.*DEVELOPMENT_TEAM: //p' project.yml)"
# Updates compare this number. The commit count only grows.
BUILD="$(git rev-list --count HEAD)"
REPO="https://github.com/Alexanderhnj/svglance"
DIST="$PWD/dist"
# Away from iCloud, which adds data that breaks signing.
WORK="${RUNNER_TEMP:-/private/tmp}/svglance-release"

say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

NOTARY=()
if [[ "$NOTARIZE" == 1 ]]; then
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then NOTARY=(--keychain-profile "$NOTARY_PROFILE")
  elif [[ -n "${NOTARY_KEY_PATH:-}" ]]; then NOTARY=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
  else die "set NOTARY_PROFILE, or NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER_ID"; fi
fi

rm -rf "$WORK" "$DIST"
mkdir -p "$WORK" "$DIST"
APP="$WORK/SVGlance.app"

say "Building SVGlance $VERSION ($BUILD)"
SIGNING=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)
[[ "$SIGN" == 1 ]] && SIGNING=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" OTHER_CODE_SIGN_FLAGS=--timestamp)
xcodebuild archive -quiet -project "SVG Glance.xcodeproj" -scheme SVGlance -destination "generic/platform=macOS" \
  -archivePath "$WORK/SVGlance.xcarchive" -derivedDataPath "$WORK/DerivedData" CURRENT_PROJECT_VERSION="$BUILD" "${SIGNING[@]}"

if [[ "$SIGN" == 1 ]]; then
  # Exporting also signs the parts inside Sparkle, which Apple asks for.
  cat > "$WORK/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
  <key>teamID</key><string>$TEAM</string>
</dict></plist>
PLIST
  xcodebuild -exportArchive -quiet -archivePath "$WORK/SVGlance.xcarchive" -exportPath "$WORK" -exportOptionsPlist "$WORK/export.plist"
else
  ditto "$WORK/SVGlance.xcarchive/Products/Applications/SVGlance.app" "$APP"
fi

say "Checking the app"
codesign --verify --deep --strict "$APP"
for BUNDLE in "$APP/Contents/PlugIns/"*.appex "$APP/Contents/XPCServices/"*.xpc; do
  # Read it all first: with pipefail, grep -q can stop codesign early and look like a failure.
  ENTITLEMENTS="$(codesign -d --entitlements - --xml "$BUNDLE" 2>/dev/null)"
  [[ "$ENTITLEMENTS" == *com.apple.security.app-sandbox* ]] || die "not in a sandbox: $BUNDLE"
  [[ "$SIGN" == 0 || "$ENTITLEMENTS" != *get-task-allow* ]] || die "still a debug build: $BUNDLE"
done
[[ "$(lipo -archs "$APP/Contents/MacOS/SVGlance")" == *x86_64* && "$(lipo -archs "$APP/Contents/MacOS/SVGlance")" == *arm64* ]] || die "not for both kinds of Mac"
[[ -n "$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$APP/Contents/Info.plist")" ]] || die "no update key, so this version could never update"

say "Making the DMG"
scripts/package-dmg.sh "$APP" "$DIST/SVGlance.dmg"

if [[ "$SIGN" == 1 ]]; then codesign --sign "Developer ID Application" --timestamp "$DIST/SVGlance.dmg"; fi
if [[ "$NOTARIZE" == 1 ]]; then
  say "Asking Apple to check it"
  xcrun notarytool submit "$DIST/SVGlance.dmg" "${NOTARY[@]}" --wait --timeout 30m
  xcrun stapler staple "$DIST/SVGlance.dmg"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DIST/SVGlance.dmg"
fi

say "Writing the update feed"
if [[ "$SIGN" == 1 ]]; then
  SIGN_UPDATE="$(find "$WORK/DerivedData/SourcePackages/artifacts" -type f -path '*/bin/sign_update' -not -path '*old*' | head -n1)"
  if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
    SIGNATURE="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - "$DIST/SVGlance.dmg")"
  else
    SIGNATURE="$("$SIGN_UPDATE" --account svglance "$DIST/SVGlance.dmg")"
  fi
  [[ "$SIGNATURE" == *edSignature* ]] || die "the update was not signed: $SIGNATURE"
  python3 scripts/appcast.py "$VERSION" "$BUILD" "$REPO" "$SIGNATURE" CHANGELOG.md > "$DIST/appcast.xml"
else
  echo "Skipped, because the build is not signed."
fi
(cd "$DIST" && shasum -a 256 SVGlance.dmg > SHA256SUMS.txt)

say "Done"
ls -lh "$DIST"
