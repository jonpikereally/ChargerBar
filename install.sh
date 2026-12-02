#!/bin/zsh
# Build ChargerBar and install it to ~/Applications, then launch it. Run from
# Terminal: apps can't run from inside Dropbox, and Claude's sandbox can't
# write to ~/Applications.
set -e
cd "$(dirname "$0")"
fail() {
  echo
  echo "Error $1: $2"
  echo "Look up this code on the ChargerBar error list:"
  echo "  https://github.com/jonpikereally/ChargerBar/blob/main/ERRORS.md"
  exit 1
}
./build.sh
APP="$HOME/Applications/ChargerBar.app"
pkill -x ChargerBar 2>/dev/null || true
sleep 0.5
mkdir -p ~/Applications || fail CB-601 "Couldn't create ~/Applications."
rm -rf "$APP"
ditto --norsrc ChargerBar.app "$APP" || fail CB-601 "Couldn't copy ChargerBar into ~/Applications."
# Sign outside Dropbox, after stripping xattrs, so the sync client can't slip any in between.
xattr -cr "$APP"
codesign --force --sign - "$APP" || fail CB-602 "Couldn't sign ChargerBar for this Mac."
open "$APP" || fail CB-603 "ChargerBar was installed but couldn't be opened. Open it from ~/Applications yourself."
echo "Installed $APP"
echo "Look for the bolt icon in your menu bar."
