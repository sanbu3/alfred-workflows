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
# Custom sounds are optional. The normal build uses macOS system sounds.
audio_library="${TIMER_SOUND_LIBRARY:-}"
resources="$stage/$app/Contents/Resources"
if [[ -n "$audio_library" ]]; then
    for mapping in '提示与结算/新任务.wav|TimerStarted.wav' '提示与结算/计时结束.wav|TimerEnded.wav' '科幻设备/拒绝访问.wav|TimerCancelled.wav'; do
        original="${mapping%%|*}"
        filename="${mapping#*|}"
        if [[ ! -f "$audio_library/$original" ]]; then
            echo "缺少计时音效：$original" >&2
            exit 1
        fi
        cp -X "$audio_library/$original" "$resources/$filename"
    done
fi
swiftc -O -target arm64-apple-macosx14.0 main.swift -o "$stage/$app/Contents/MacOS/TimerApp"
codesign --force --sign - "$stage/$app"
codesign --verify --strict "$stage/$app"
(cd "$stage" && zip -qr timer.alfredworkflow info.plist icon.png "$app")
cp "$stage/timer.alfredworkflow" timer.alfredworkflow
