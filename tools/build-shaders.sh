#!/bin/sh
# Compiles the shaders into the app. Called by Xcode with its own environment.
set -e
S="$SRCROOT/Kit/Sources/RenderKit/Shaders"; T="${DERIVED_FILE_DIR:-/tmp}/switchback.metal"; mkdir -p "$(dirname "$T")"
cat "$S"/*.metal > "$T"
case "$PLATFORM_NAME" in macosx) V="-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET";; iphonesimulator) V="-mios-simulator-version-min=$IPHONEOS_DEPLOYMENT_TARGET";; *) V="-mios-version-min=$IPHONEOS_DEPLOYMENT_TARGET";; esac
xcrun -sdk "$PLATFORM_NAME" metal $V -std=metal3.1 -ffast-math -w "$T" -o "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Switchback.metallib"
