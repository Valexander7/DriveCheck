#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:-$PWD/.build/DriveCheck.app}"
codesign --verify --strict --deep "$app"
mkdir -p .build/modules
swiftc -swift-version 5 -module-cache-path "$PWD/.build/modules" -parse-as-library \
    Sources/{Records,Runner,Compare,Session}.swift Tests/Logic.swift -o .build/logic
.build/logic
clang -Wall -Wextra -Werror Tests/Probe.c -o .build/fixture-probe
python3 Tests/Packaged.py "$app" .build/fixture-probe
"$app/Contents/MacOS/DriveCheck" --ui-check
"$app/Contents/MacOS/DriveCheck" --preview | python3 Tests/PreviewChecks.py
