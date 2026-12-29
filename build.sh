#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app="build/CCF会议倒计时.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swift Tools/Icon.swift build/Countdown.iconset
iconutil -c icns build/Countdown.iconset -o "$app/Contents/Resources/Hourglass.icns"
# A build over 3.1 may still contain the previous icon file.
rm -f "$app/Contents/Resources/Countdown.icns"
xcrun swiftc -O -parse-as-library -target arm64-apple-macosx14.0 Sources/*.swift -o "$app/Contents/MacOS/ConferenceCountdown" -framework AppKit -framework SwiftUI -framework Combine
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/{seed.json,directory.json,allconf.json,DataSources.txt} "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict --verbose=2 "$app"
echo "$PWD/$app"
