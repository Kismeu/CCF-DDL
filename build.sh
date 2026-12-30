#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
app="build/CCF会议倒计时.app"
frameworks="$app/Contents/Frameworks"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$frameworks"
xcrun swift Tools/Icon.swift build/Countdown.iconset
iconutil -c icns build/Countdown.iconset -o "$app/Contents/Resources/Countdown.icns"
rm -f "$app/Contents/Resources/Hourglass.icns"

# Unpack the pinned, pre-signed Sparkle distribution without flattening framework links.
/usr/bin/shasum -a 256 -c Vendor/SHA256SUMS
rm -rf "$frameworks/Sparkle.framework"
/usr/bin/tar -xJf Vendor/Sparkle-2.11.2.tar.xz -C "$frameworks"
/usr/bin/codesign --verify --deep --strict "$frameworks/Sparkle.framework"
xcrun swiftc -O -parse-as-library -target arm64-apple-macosx14.0 Sources/*.swift \
    -o "$app/Contents/MacOS/ConferenceCountdown" -framework AppKit -framework SwiftUI -framework Combine \
    -F "$frameworks" -framework Sparkle -Xlinker -rpath -Xlinker '@executable_path/../Frameworks'
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/{seed.json,directory.json,allconf.json,DataSources.txt} Vendor/Sparkle-LICENSE.txt "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "$PWD/$app"
