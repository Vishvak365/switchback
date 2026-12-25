#!/bin/zsh
# Compiles the Mac app and prints only what is wrong. Run tools/build-app.sh for an app to open.
cd "$(dirname "$0")/.."; xcodebuild -project Switchback.xcodeproj -scheme Switchback -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath build/work build 2>&1 | grep -E "error:|BUILD (SUCC|FAIL)" | cut -c1-330 | sort -u
