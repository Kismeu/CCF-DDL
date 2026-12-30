#!/bin/zsh
# Verify a local publication or the live channel from the matching release checkout.
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
scratch="$(mktemp -d "$PWD/build/verify.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
mode="${1:---local}"
case "$mode" in
    --local) folder="$PWD/build/publish" ;;
    --online) folder="$scratch" ;;
    *) echo "Usage: ./check-update.sh [--online]" >&2; exit 2 ;;
esac
xcrun swift Tools/VerifyUpdate.swift "$mode" "$folder"
/usr/bin/ditto -x -k "$folder/v$version/CCF-Countdown-v$version-macOS-arm64.zip" "$scratch/unpacked"
app="$scratch/unpacked/CCF会议倒计时.app"
/usr/bin/codesign --verify --deep --strict "$app"
/usr/bin/cmp "$app/Contents/Info.plist" Resources/Info.plist
/usr/bin/cmp "$app/Contents/Resources/Sparkle-LICENSE.txt" Vendor/Sparkle-LICENSE.txt
test -x "$app/Contents/MacOS/ConferenceCountdown"
test -s "$app/Contents/Resources/Countdown.icns"
echo "PASS: macOS bundle signature, application identity, icon and embedded Sparkle runtime."
