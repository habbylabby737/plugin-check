#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"
/usr/bin/python3 -IB -m unittest discover -s Tests
./script/test_pages.sh
xcrun swiftc -swift-version 5 -parse-as-library Models/WatchLogic.swift Tests/WatchChecks.swift -o .build/check-watch
.build/check-watch
xcrun swiftc -swift-version 5 -parse-as-library Services/StartAtLogin.swift Tests/LoginChecks.swift -o .build/check-login
.build/check-login
