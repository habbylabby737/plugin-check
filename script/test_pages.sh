#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" .build/page-checks
/usr/bin/python3 -IB - <<'PY'
import json,hashlib,pathlib
key=hashlib.sha256(b"sample-0\ncapture\nCapture\nhttps://chatgpt.com/plugins/example").hexdigest()
data={key:dict(date="Sample date",pageVersion="2",openInApp=False)}
pathlib.Path(".build/page-checks/web-checks.json").write_text(json.dumps(data))
PY
xcrun swiftc -swift-version 5 -parse-as-library Models/*.swift Tests/PageChecks.swift -o .build/page-checks/run
.build/page-checks/run
