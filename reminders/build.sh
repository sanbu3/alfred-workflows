#!/bin/bash
set -eu
cd "$(dirname "$0")"
swiftc -O -target arm64-apple-macosx14.0 main.swift AI.swift -o RemindersHelper.app/Contents/MacOS/reminders-helper
xattr -cr RemindersHelper.app
codesign --force --sign - RemindersHelper.app
