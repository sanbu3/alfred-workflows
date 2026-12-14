#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="随手计时.app"
mkdir -p "$stage/$app/Contents/MacOS"
cp -X info.plist icon.png "$stage/"
cp -X "$app/Contents/Info.plist" "$stage/$app/Contents/"
cp -RX "$app/Contents/Resources" "$stage/$app/Contents/"
swiftc -O -target arm64-apple-macosx14.0 main.swift -o "$stage/$app/Contents/MacOS/TimerApp"
codesign --force --sign - "$stage/$app"
codesign --verify --strict "$stage/$app"
(cd "$stage" && zip -qr timer.alfredworkflow info.plist icon.png "$app")
cp "$stage/timer.alfredworkflow" timer.alfredworkflow
