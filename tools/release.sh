#!/bin/zsh
# Makes build/Switchback-mac.zip, the download for a GitHub release, from the last commit.
# Publish it as: gh release create v<version> build/Switchback-mac.zip. The app finds updates by that tag and file name.
# It builds in a temporary folder because the compiler writes source paths into the app.
set -e; cd "$(dirname "$0")/.."; root=$PWD; t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
# The pictures have to show the app that is about to be released.
tools/pictures.py --check
if [ -n "$(git status --porcelain README.md docs/pictures screenshots tools App Kit)" ]; then echo "error: commit your changes first, a release is made from the last commit"; exit 1; fi
git clone -q . "$t/switchback"; cd "$t/switchback"
xcodebuild -project Switchback.xcodeproj -scheme Switchback -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath "$t/work" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
app="$t/work/Build/Products/Release/Switchback.app"; notes="$app/Contents/Resources/Licences"
mkdir "$notes"; cp LICENSE docs/CREDITS.md docs/licences/*.txt "$notes"
codesign --force --sign - "$app"; codesign --verify --deep --strict "$app"
if codesign -d --entitlements - "$app" 2>/dev/null | grep -q get-task-allow; then echo "error: the app still allows debugging"; exit 1; fi
if grep -rqaF "$HOME" "$app"; then echo "error: the app contains your home folder's path"; exit 1; fi
mkdir -p "$root/build"; rm -f "$root/build/Switchback-mac.zip"; ditto -c -k --norsrc --keepParent "$app" "$root/build/Switchback-mac.zip"
cd "$root/build"; shasum -a 256 Switchback-mac.zip
