#!/bin/bash
#
# Packages NightDim.app into a distributable .dmg with the classic drag-to-install
# layout: the app icon on the left and an "Applications" shortcut on the right, so
# the user just drags across to install (the same UX as Chrome, Slack, etc.).
#
# Requires `create-dmg`:   brew install create-dmg
#
# Usage:
#   ./package_dmg.sh /path/to/NightDim.app
#
# Tip: get the built app path from Xcode via
#   Product → Archive → Distribute App → Copy App  (a properly signed Release build),
# or Product → Show Build Folder in Finder → Products/Release/NightDim.app
#
set -euo pipefail
cd "$(dirname "$0")"

APP="${1:-}"
if [ -z "$APP" ] || [ ! -f "$APP/Contents/MacOS/NightDim" ] || [ "$(basename "$APP")" != "NightDim.app" ]; then
  echo "Usage: ./package_dmg.sh /path/to/NightDim.app"
  exit 1
fi

if ! command -v create-dmg >/dev/null 2>&1; then
  echo "❌ create-dmg not found."
  echo "   Install it with:  brew install create-dmg"
  exit 1
fi

DMG="NightDim.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/payload"

echo "▸ Staging $(basename "$APP")"
ditto "$APP" "$STAGE/payload/NightDim.app"

echo "▸ Building DMG (drag-to-Applications layout)"
# --icon places the app on the left; --app-drop-link adds the Applications alias
# on the right. Coordinates are within the 600x400 window.
create-dmg \
  --volname "NightDim" \
  --window-pos 200 120 \
  --window-size 600 400 \
  --icon-size 120 \
  --icon "NightDim.app" 150 190 \
  --hide-extension "NightDim.app" \
  --app-drop-link 450 190 \
  --no-internet-enable \
  "$STAGE/$DMG" \
  "$STAGE/payload"

mv -f "$STAGE/$DMG" "$DMG"
echo ""
echo "✅ Created $PWD/$DMG"
echo "   For public release, code-sign + notarize the .app BEFORE running this,"
echo "   then notarize/staple the .dmg too. See RELEASE.md."
