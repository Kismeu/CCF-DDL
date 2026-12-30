#!/bin/zsh
# Prepare a reviewed release locally. This script never creates keys or pushes changes.
set -euo pipefail
cd "${0:A:h}"
tools="${SPARKLE_BIN:-$PWD/build/Dependencies/Sparkle-2.11.2/bin}"
account="com.kismet.ccfcountdown.sparkle"
if [[ ! -x "$tools/sign_update" || ! -x "$tools/generate_keys" ]]; then
    echo "Set SPARKLE_BIN to the official Sparkle 2.11.2 bin directory. See docs/RELEASING.md." >&2
    exit 1
fi
app="build/CCF会议倒计时.app"
info="$app/Contents/Info.plist"
if ! /usr/bin/cmp -s "$info" Resources/Info.plist; then
    echo "Run ./build.sh with the intended release version first." >&2
    exit 1
fi
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$info")"
note="ReleaseNotes/v$version.txt"
if [[ ! -s "$note" ]]; then echo "Missing $note" >&2; exit 1; fi
if [[ "$("$tools/generate_keys" --account "$account" -p)" != "$(/usr/bin/plutil -extract SUPublicEDKey raw "$info")" ]]; then
    echo "No matching project update key in the current login Keychain. Nothing was published." >&2
    exit 1
fi
/usr/bin/codesign --verify --deep --strict "$app"
out="$PWD/build/publish"
mkdir -p "$out/v$version"
filename="CCF-Countdown-v$version-macOS-arm64.zip"
archive="$out/v$version/$filename"
stage="$(mktemp -d "$PWD/build/signing.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
# ditto preserves the executable bit and the symbolic links inside Sparkle.
COPYFILE_DISABLE=1 /usr/bin/ditto -c -k --norsrc --noextattr --keepParent "$app" "$stage/$filename"
/usr/bin/ditto -x -k "$stage/$filename" "$stage/check"
/usr/bin/codesign --verify --deep --strict "$stage/check/CCF会议倒计时.app"
# Compare links as links. Following Versions/Current twice confuses macOS diff.
/usr/sbin/mtree -c -k type,mode,link,sha256digest -p "$app" > "$stage/manifest"
/usr/sbin/mtree -f "$stage/manifest" -p "$stage/check/CCF会议倒计时.app"
sig="$("$tools/sign_update" --account "$account" -p "$stage/$filename")"
"$tools/sign_update" --account "$account" --verify "$stage/$filename" "$sig"
xcrun swift Tools/MakeAppcast.swift "$info" "$stage/$filename" "$sig" "$note" "$stage/appcast.xml"
"$tools/sign_update" --account "$account" -p "$stage/appcast.xml"
"$tools/sign_update" --account "$account" --verify "$stage/appcast.xml"
mv "$stage/$filename" "$archive"
(cd "$out/v$version"; /usr/bin/shasum -a 256 "$filename" > SHA256SUMS.txt)
mv "$stage/appcast.xml" "$out/appcast.xml"
./check-update.sh
echo "Ready for review: $out/v$version/ and $out/appcast.xml"
