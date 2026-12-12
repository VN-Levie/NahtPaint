#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${NAHTPAINT_APP_OUTPUT:-$PWD/build/NahtPaint.app}"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
test "$version" = "$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
test "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" = "$(plutil -extract CFBundleVersion raw Resources/Info.plist)"
case "$(lipo -archs "$app/Contents/MacOS/NahtPaint")" in
    "arm64 x86_64"|"x86_64 arm64") ;;
    *) echo "Release requires both Apple Silicon and Intel binaries." >&2; exit 1 ;;
esac
codesign --verify --deep --strict --all-architectures "$app"
name="NahtPaint-$version-macOS-universal.zip"
ditto -c -k --norsrc --noqtn --keepParent "$app" "build/$name"
(cd build && shasum -a 256 "$name" > "$name.sha256")
scripts/sign-appcast.sh "build/$name"
