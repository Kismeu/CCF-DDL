#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
xcrun swiftc -D CHECKS -parse-as-library -target arm64-apple-macosx14.0 Sources/{Content,DeadlineCore,Catalog,Selections,Model}.swift Tests/CatalogChecks.swift -o build/CatalogChecks
build/CatalogChecks
