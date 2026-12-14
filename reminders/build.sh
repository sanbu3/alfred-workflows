#!/bin/bash
set -eu
cd "$(dirname "$0")"
swiftc -O -target arm64-apple-macosx14.0 main.swift -o RemindersHelper.app/Contents/MacOS/reminders-helper
codesign --force --sign - RemindersHelper.app
