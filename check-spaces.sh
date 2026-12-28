#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
sources=(Sources/*.swift)
xcrun swiftc -D CHECKS -parse-as-library -target arm64-apple-macosx14.0 ${sources:#Sources/Entry.swift} Tests/WindowChecks.swift -o build/WindowChecks
xcrun swiftc -D CHECKS -parse-as-library -target arm64-apple-macosx14.0 Tests/SpaceProbe.swift -o build/SpaceProbe
build/WindowChecks space
test -s build/QA/space/terminated.txt
