#!/bin/bash
# Writes build/appcast.xml, the feed Sparkle reads to update the GitHub download: one entry for
# this release's dmg, signed with the update key. The release workflow attaches it to the release,
# so the app's feed (releases/latest/download/appcast.xml) always means the latest published one.
#
#   Tools/make-appcast.sh <version> [download URL]
#
# The key comes from SPARKLE_PRIVATE_KEY (the workflow's secret), else from this Mac's Keychain.
# Build the app and the dmg first.
set -euo pipefail
cd "$(dirname "$0")/.."

version=${1:?Give the version, e.g. Tools/make-appcast.sh 0.3.0}
dmg="build/Calbar-$version.dmg"
url=${2:-"https://github.com/ItsMrAkhil/calbar/releases/download/v$version/Calbar-$version.dmg"}
plist=build/Calbar.app/Contents/Info.plist
[ -f "$dmg" ] || { echo "Make the dmg first: Tools/make-dmg.sh $version" >&2; exit 1; }

build=$(plutil -extract CFBundleVersion raw "$plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
sign=.build/artifacts/sparkle/Sparkle/bin/sign_update
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    signature=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign" --ed-key-file - "$dmg")
else
    signature=$("$sign" --account calbar "$dmg")
fi
# sign_update prints: sparkle:edSignature="…" length="…"
[[ $signature == sparkle:edSignature=*length=* ]] || { echo "Signing failed: $signature" >&2; exit 1; }

cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Calbar</title>
    <item>
      <title>Calbar $version</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/ItsMrAkhil/calbar/releases/tag/v$version</sparkle:fullReleaseNotesLink>
      <enclosure url="$url" type="application/octet-stream" $signature />
    </item>
  </channel>
</rss>
XML
echo build/appcast.xml
