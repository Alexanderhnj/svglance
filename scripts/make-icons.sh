#!/usr/bin/env bash
# Rebuilds every icon and website picture from the sources in design/. Needs only a Mac with Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."

ICONS="SVG Glance/Assets.xcassets/AppIcon.appiconset"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# macOS app icons sit on a 1024 grid with the tile at 824, so the artwork gets a 100 px margin.
framed() {
  local inner
  inner="$(sed -e 's/^<svg xmlns="[^"]*" width="512" height="512"/<svg x="100" y="96" width="824" height="824"/' "$1")"
  printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs><filter id="tile" x="-10%%" y="-10%%" width="120%%" height="125%%"><feDropShadow dx="0" dy="10" stdDeviation="10" flood-color="#000" flood-opacity=".3"/></filter></defs><g filter="url(#tile)">%s</g></svg>' "$inner" > "$2"
}
framed design/app-icon.svg "$TMP/large.svg"
framed design/app-icon-small.svg "$TMP/small.svg"

ln -s "$PWD/$ICONS" "$TMP/icons"
swiftc scripts/render-svg.swift -o "$TMP/render"
jobs=()
for spec in 16:16 32:16@2x 32:32; do jobs+=("$TMP/small.svg" "${spec%%:*}" "${spec%%:*}" "$ICONS/AppIcon-${spec#*:}.png"); done
for spec in 64:32@2x 128:128 256:128@2x 256:256 512:256@2x 512:512 1024:512@2x; do
  jobs+=("$TMP/large.svg" "${spec%%:*}" "${spec%%:*}" "$ICONS/AppIcon-${spec#*:}.png")
done
jobs+=(design/app-icon.svg 512 512 docs/assets/app-icon.png)
jobs+=(design/app-icon.svg 180 180 docs/assets/apple-touch-icon.png)
jobs+=(design/app-icon-small.svg 32 32 docs/assets/favicon-32.png)
jobs+=(design/pictures/card.html 1200 630 docs/assets/og-image.png)
jobs+=(design/pictures/card.html 1600 760 docs/images/hero.png)
jobs+=(design/pictures/dmg-background.html 1320 840 release/dmg-background.png)
"$TMP/render" "${jobs[@]}"
sips -s dpiWidth 144 -s dpiHeight 144 release/dmg-background.png >/dev/null # drawn at 2x, shown at 660 × 420
cp design/app-icon-small.svg docs/assets/favicon.svg
cp design/menu-bar.svg "SVG Glance/Assets.xcassets/MenuBarIcon.imageset/menu-bar.svg"
