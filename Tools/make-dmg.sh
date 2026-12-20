#!/bin/bash
# Packs build/Calbar.app into a disk image with a laid-out window: the app on the left,
# Applications on the right, and an arrow between them. The disk shows the app icon with an
# eject badge.
#
#   Tools/make-dmg.sh <version>     → build/Calbar-<version>.dmg
#
# Uses dmgbuild, installed into build/dmg-venv the first time.
set -euo pipefail
cd "$(dirname "$0")/.."

version=${1:?Give the version, e.g. Tools/make-dmg.sh 0.1.0}
app=build/Calbar.app
dmg="build/Calbar-$version.dmg"
[ -d "$app" ] || { echo "Build the app first: ./build.sh" >&2; exit 1; }

venv=build/dmg-venv
if [ ! -x "$venv/bin/dmgbuild" ]; then
    python3 -m venv "$venv"
    "$venv/bin/pip" install --quiet --disable-pip-version-check "dmgbuild==2.0.0"
fi

# The background at 1x and 2x, in one file so Retina screens get the sharp one.
swift Tools/dmg-background.swift build/dmg-background
tiffutil -cathidpicheck build/dmg-background.png build/dmg-background@2x.png -out build/dmg-background.tiff >/dev/null
swift Tools/volume-icon.swift Resources/AppIcon.icns build/VolumeIcon.icns

rm -f "$dmg"
"$venv/bin/dmgbuild" -s Tools/dmg-settings.py -D app="$app" -D background=build/dmg-background.tiff -D icon=build/VolumeIcon.icns \
    "Calbar" "$dmg" >/dev/null
# With a Developer ID (see build.sh), the disk image is signed too, ready for Tools/notarize.sh.
if [ -n "${DEVELOPER_ID:-}" ]; then
    codesign --force --timestamp --sign "$DEVELOPER_ID" "$dmg"
fi
echo "$dmg"
