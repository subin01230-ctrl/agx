#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d "${TMPDIR:-/tmp}/agx-session-test.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/SessionCheck.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
sed 's/AGXLLM/SessionCheck/g;s/local.agx.llm/local.agx.session-check/g' gui/Info.plist > "$app/Info.plist"
cp gui/chat-storage.js "$app/Resources/"
xcrun swiftc -parse-as-library -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/agx-llm-swift-cache" \
    -target "$(uname -m)-apple-macos14.0" gui/AGXSession.swift gui/UsageHistory.swift gui/SavedSessions.swift \
    gui/ChatStorage.swift tests/session-restore.swift -o "$app/MacOS/SessionCheck"
"$app/MacOS/SessionCheck"
