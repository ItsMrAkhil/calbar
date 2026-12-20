#!/bin/bash
# Sends a signed app or dmg to Apple to be notarized, waits for the answer, and staples the
# ticket to it, so macOS opens it without asking, even offline.
#
#   Tools/notarize.sh build/Calbar.app
#   Tools/notarize.sh build/Calbar-0.1.0.dmg
#
# Credentials, from an App Store Connect API key:
#   - on GitHub: NOTARY_KEY (the .p8 file's contents), NOTARY_KEY_ID and NOTARY_ISSUER
#     (empty for an Individual Key);
#   - on a Mac: a profile saved with `xcrun notarytool store-credentials`. The default is the
#     `link-director` profile Link Director already uses: the key works for every app of the team.
#     NOTARY_PROFILE names another.
set -euo pipefail
cd "$(dirname "$0")/.."

target=${1:?Give the app or dmg to notarize}
[ -e "$target" ] || { echo "No such file: $target" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ -n "${NOTARY_KEY:-}" ]; then
    printf '%s\n' "$NOTARY_KEY" > "$work/key.p8"
    auth=(--key "$work/key.p8" --key-id "${NOTARY_KEY_ID:?Set NOTARY_KEY_ID}")
    [ -z "${NOTARY_ISSUER:-}" ] || auth+=(--issuer "$NOTARY_ISSUER")
else
    auth=(--keychain-profile "${NOTARY_PROFILE:-link-director}")
fi

# An app goes up as a zip; a dmg goes up as it is.
upload=$target
if [ -d "$target" ]; then
    upload="$work/$(basename "$target" .app).zip"
    ditto -c -k --keepParent "$target" "$upload"
fi

result=$(xcrun notarytool submit "$upload" "${auth[@]}" --wait --output-format json)
status=$(printf '%s' "$result" | plutil -extract status raw -o - -)
if [ "$status" != Accepted ]; then
    id=$(printf '%s' "$result" | plutil -extract id raw -o - -)
    echo "Apple didn't notarize $target: $status" >&2
    xcrun notarytool log "$id" "${auth[@]}" >&2 || true
    exit 1
fi
xcrun stapler staple "$target"
echo "Notarized $target"
