#!/bin/zsh
# Makes build/Switchback.app for this Mac.
set -e; cd "$(dirname "$0")/.."
xcodebuild -project Switchback.xcodeproj -scheme Switchback -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath build/work build | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
rm -rf build/Switchback.app; ditto build/work/Build/Products/Release/Switchback.app build/Switchback.app; echo "build/Switchback.app"
