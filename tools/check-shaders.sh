#!/bin/zsh
# Compiles the shaders the way the app does and prints only errors.
cd "$(dirname "$0")/../Kit/Sources/RenderKit/Shaders"; t=$(mktemp -d); cat *.metal > $t/all.metal; xcrun metal -std=metal3.1 -c $t/all.metal -o $t/all.air 2>&1 | grep -E "error" | cut -c1-220 | head -${1:-12}; echo "shaders checked"
