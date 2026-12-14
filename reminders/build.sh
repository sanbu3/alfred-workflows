#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/RemindersHelper.app"
mkdir -p "$app/Contents/MacOS"
cp -X RemindersHelper.app/Contents/Info.plist "$app/Contents/"
cp -RX RemindersHelper.app/Contents/Resources "$app/Contents/"
swiftc -O -target arm64-apple-macosx14.0 main.swift AI.swift Editor.swift -o "$app/Contents/MacOS/reminders-helper"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
cp -R "$app/Contents/" RemindersHelper.app/Contents/
