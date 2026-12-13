#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:---run}"
case "$MODE" in
    --build|--universal|--demo|--run) ;;
    --preview) [[ $# -eq 3 ]] || { echo "Expected --preview <demo|fixture> <folder>" >&2; exit 2; } ;;
    *) echo "Use --build, --universal, --demo, --preview <demo|fixture> <folder> or --run" >&2; exit 2 ;;
esac
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" dist
FINAL="$PWD/dist/Plugin Check.app"
if [[ -L "$FINAL" ]] || { [[ -e "$FINAL" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$FINAL/Contents/Info.plist")" != "io.github.plugincheck.mac" ]]; }; then
    echo "Move the unrelated item out of dist/ before building." >&2
    exit 1
fi

# A fresh bundle keeps stale resources out of the signature and release archive.
STAGE="$(mktemp -d "$PWD/.build/bundle.XXXXXXXX")"
APP="$STAGE/Plugin Check.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
build_one() {
    xcrun swiftc -swift-version 5 -target "$1-apple-macosx14.0" -module-name PluginCheck \
        -parse-as-library -O -whole-module-optimization -file-prefix-map "$PWD"=. \
        App/*.swift Models/*.swift Services/*.swift Stores/*.swift Views/*.swift -o "$2"
}
BIN="$APP/Contents/MacOS/PluginCheck"
if [[ "$MODE" == "--universal" ]]; then
    build_one arm64 "$STAGE/PluginCheck-arm64"
    build_one x86_64 "$STAGE/PluginCheck-x86_64"
    xcrun lipo -create "$STAGE/PluginCheck-arm64" "$STAGE/PluginCheck-x86_64" -output "$BIN"
else
    build_one "$(uname -m)" "$BIN"
fi
cp Resources/Info.plist "$APP/Contents/"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp Resources/web-checks.json Services/catalog.py Resources/PluginCheck.icns "$APP/Contents/Resources/"
plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict --deep "$APP"
if [[ -e "$FINAL" ]]; then mv "$FINAL" "$STAGE/previous"; fi
if ! mv "$APP" "$FINAL"; then
    if [[ -d "$STAGE/previous" && ! -e "$FINAL" ]]; then mv "$STAGE/previous" "$FINAL"; fi
    exit 1
fi
# This temporary directory contains only build products created by this script.
rm -rf -- "$STAGE"
case "$MODE" in
    --build|--universal) echo "Built $FINAL" ;;
    --preview) "$FINAL/Contents/MacOS/PluginCheck" --preview "$2" "$3" ;;
    --demo) /usr/bin/open -n "$FINAL" --args --demo ;;
    --run) /usr/bin/open "$FINAL" ;;
esac
