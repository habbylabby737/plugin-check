#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" .build/App.iconset
xcrun swiftc script/icon.swift -o .build/make-icon
.build/make-icon .build/App.iconset
iconutil -c icns .build/App.iconset -o Resources/PluginCheck.icns
