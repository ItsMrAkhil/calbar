#!/bin/bash
# Builds build/Calbar.app and signs it. ./build.sh --run also (re)starts it.
#
# Signing: with DEVELOPER_ID set (e.g. "Developer ID Application: Name (TEAMID)"), that certificate
# and the hardened runtime, for everyone. With SIGN_IDENTITY set (e.g. "Apple Development"), that
# certificate: macOS then keeps Calbar's calendar permission from one build to the next. Otherwise an
# ad-hoc signature, for this Mac only, and macOS may ask for calendar access again after a rebuild.
#
# Google and Microsoft sign-in need OAuth client IDs: see Config.example.env.
set -euo pipefail
cd "$(dirname "$0")"

# Use the Command Line Tools unless Xcode is set up and its licence accepted.
if ! swift --version >/dev/null 2>&1; then
  export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi

swift build -c release
APP=build/Calbar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Calbar "$APP/Contents/MacOS/Calbar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  plutil -replace CFBundleIconFile -string AppIcon "$APP/Contents/Info.plist"
fi

# OAuth client IDs, from Config.local.env or the environment.
if [ -f Config.local.env ]; then
  set -a
  # shellcheck disable=SC1091
  . ./Config.local.env
  set +a
fi
plist="$APP/Contents/Info.plist"
plutil -replace CalbarGoogleClientID -string "${GOOGLE_CLIENT_ID:-}" "$plist"
plutil -replace CalbarGoogleClientSecret -string "${GOOGLE_CLIENT_SECRET:-}" "$plist"
plutil -replace CalbarMicrosoftClientID -string "${MICROSOFT_CLIENT_ID:-}" "$plist"

# Sparkle, which installs updates.
mkdir -p "$APP/Contents/Frameworks"
ditto .build/release/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/Calbar"

if [ -n "${DEVELOPER_ID:-}" ]; then
  # The hardened runtime and a timestamp are what notarization asks for. Sparkle's helpers are
  # signed inside out, as Sparkle's documentation describes, and the downloader keeps its entitlements.
  sign() { codesign --force --timestamp --options runtime --sign "$DEVELOPER_ID" "$@"; }
  sparkle="$APP/Contents/Frameworks/Sparkle.framework"
  sign "$sparkle/Versions/B/XPCServices/Installer.xpc"
  sign --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
  sign "$sparkle/Versions/B/Autoupdate"
  sign "$sparkle/Versions/B/Updater.app"
  sign "$sparkle"
  sign --entitlements Resources/Calbar.entitlements "$APP"
else
  # Sparkle.framework keeps the signature it ships with.
  codesign --force --entitlements Resources/Calbar.entitlements --sign "${SIGN_IDENTITY:--}" "$APP"
fi
echo "Built $APP"

if [ "${1:-}" = "--run" ]; then
  pkill -x Calbar 2>/dev/null || true
  sleep 0.3
  open "$APP"
fi
