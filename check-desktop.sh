#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
xcrun swift Tools/Icon.swift build/Countdown.iconset
iconutil -c icns build/Countdown.iconset -o build/ShortcutChecks.icns
xcrun swiftc -D CHECKS -parse-as-library -target arm64-apple-macosx14.0 Sources/{Content,DeadlineCore,Catalog,Selections,Model,DesktopShortcut,SoftwareUpdates}.swift Tests/DesktopChecks.swift -o build/DesktopChecks
build/DesktopChecks
