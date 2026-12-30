#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
xcrun swiftc -D CHECKS -parse-as-library -target arm64-apple-macosx14.0 Sources/{Content,DeadlineCore,Catalog,Selections,Model}.swift Tests/Checks.swift -o build/checks
build/checks
if [[ "${1:-}" != "--windows" ]]; then exit 0; fi
sources=(Sources/*.swift)
xcrun swiftc -D CHECKS -parse-as-library -target arm64-apple-macosx14.0 ${sources:#Sources/Entry.swift} Tests/WindowChecks.swift -o build/WindowChecks
for mode in screens input catalog clicks multi updates layout frames-save frames-load card close quit; do
    build/WindowChecks "$mode"
    test -s "build/QA/$mode/terminated.txt"
    echo "PASS: $mode terminated cleanly"
done
