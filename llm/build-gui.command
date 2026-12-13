#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="$PWD/build"
app="$build/AGX LLM.app"
mkdir -p "$build"
stage=$(mktemp -d "$build/.build-XXXXXX")
trap 'rm -rf "$stage"' EXIT
bundle="$stage/AGX LLM.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$bundle/Contents/Helpers"
xcrun swiftc -parse-as-library -swift-version 5 -O \
    -module-cache-path "${TMPDIR:-/tmp}/agx-llm-swift-cache" \
    -target "$(uname -m)-apple-macos14.0" gui/*.swift -o "$bundle/Contents/MacOS/AGXLLM"
xcrun swiftc -parse-as-library -swift-version 5 -O \
    -module-cache-path "${TMPDIR:-/tmp}/agx-llm-swift-cache" \
    -target "$(uname -m)-apple-macos14.0" gui/page-reader/PageReader.swift -o "$bundle/Contents/Helpers/AGXPageReader"
codesign --force --sign - "$bundle/Contents/Helpers/AGXPageReader"
cp gui/Info.plist "$bundle/Contents/"
cp agx-search.py gui/chat-links.js gui/start-server.sh gui/sample-usage.py gui/AppIcon.icns "$bundle/Contents/Resources/"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
if [ -e "$app" ]; then mv "$app" "$stage/previous.app"; fi
if ! mv "$bundle" "$app"; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" "$app"; fi
    exit 1
fi
echo "앱을 만들었습니다: $app"
