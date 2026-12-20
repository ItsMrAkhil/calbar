#!/bin/bash
# Decides whether there is anything to release, and drafts the release notes.
#
#   Tools/release-check.sh [patch|minor|major]
#
# Prints key=value lines for $GITHUB_OUTPUT:
#   last     the last release's tag, or "none"
#   changed  true when the app changed since that release
#   version  the version the next release gets
# and writes the draft notes to build/release-notes.md.
set -euo pipefail
cd "$(dirname "$0")/.."

bump=${1:-patch}
case $bump in patch|minor|major) ;; *) echo "Use patch, minor or major, not \"$bump\"." >&2; exit 2 ;; esac

# Only changes here count as a change to the app; README or workflow edits alone don't make a release.
paths=(Sources Resources Package.swift Package.resolved build.sh)

last=$(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | head -1)

if [ -z "$last" ]; then
  # First release: the version in Info.plist.
  version=$(sed -n '/<key>CFBundleShortVersionString<\/key>/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' Resources/Info.plist)
  changed=true
  changes="- First release"
else
  if git diff --quiet "$last" HEAD -- "${paths[@]}"; then changed=false; else changed=true; fi
  IFS=. read -r major minor patch <<< "${last#v}"
  case $bump in
    major) major=$((major + 1)); minor=0; patch=0 ;;
    minor) minor=$((minor + 1)); patch=0 ;;
    patch) patch=$((patch + 1)) ;;
  esac
  version="$major.$minor.$patch"
  changes=$(git log --no-merges --format='- %s' "$last"..HEAD -- "${paths[@]}")
fi

mkdir -p build
cat > build/release-notes.md <<NOTES
<!-- Write what's new for people using the app, then press "Publish release". This line doesn't show. -->
## What's new

- 

<details><summary>Changes since ${last:-the start}</summary>

$changes

</details>

## Installing

1. Download **Calbar-$version.dmg** and open it.
2. Drag **Calbar** onto the **Applications** folder next to it.
3. Open Calbar from Applications. It's signed with an Apple Developer ID and notarized by
   Apple, so it opens straight away.

Calbar lives in the menu bar: the first time it opens, pick your calendars and a style.
NOTES

echo "last=${last:-none}"
echo "changed=$changed"
echo "version=$version"
