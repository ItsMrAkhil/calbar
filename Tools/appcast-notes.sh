#!/bin/bash
# Puts a published release's notes into its appcast.xml, so Sparkle's update window shows them.
# The release workflow runs it when a release is published: the notes are written on the draft.
#
#   Tools/appcast-notes.sh <tag>
set -euo pipefail
cd "$(dirname "$0")/.."

tag=${1:?Give the release tag, e.g. Tools/appcast-notes.sh v0.3.0}
mkdir -p build
rm -f build/appcast.xml
gh release download "$tag" --pattern appcast.xml --dir build

# The notes as HTML, without the installing steps: anyone updating has already installed it.
gh release view "$tag" --json body --jq .body | sed '/^<details>/,$d' > build/notes.md
gh api markdown -f text="$(cat build/notes.md)" -f mode=gfm > build/notes.html

python3 - build/appcast.xml build/notes.html <<'PY'
import re, sys
feed, notes = sys.argv[1], open(sys.argv[2]).read().replace("]]>", "]]&gt;")
xml = open(feed).read()
xml = re.sub(r"\s*<description>.*?</description>", "", xml, flags=re.S)
xml = xml.replace("</title>\n      <pubDate>",
                  "</title>\n      <description><![CDATA[\n" + notes + "\n]]></description>\n      <pubDate>", 1)
open(feed, "w").write(xml)
PY
gh release upload "$tag" build/appcast.xml --clobber
echo "Added the notes to $tag's appcast.xml"
