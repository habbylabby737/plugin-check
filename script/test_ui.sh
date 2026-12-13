#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"
xcrun swiftc -swift-version 5 -parse-as-library Models/*.swift Services/*.swift Stores/*.swift Tests/ui_verify.swift -o .build/test-ui
.build/test-ui
./script/build_and_run.sh --preview demo .build/previews
