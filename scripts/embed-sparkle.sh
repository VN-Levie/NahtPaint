#!/bin/bash
# Called after the executable and plist are complete and before outer signing.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
app="$1"
identity="$2"
name="$(basename "$app" .app)"
sdk="$root/.build/artifacts/sparkle/Sparkle"
contents="$app/Contents"
plist="$contents/Info.plist"
exe="$contents/MacOS/$name"
fw="$contents/Frameworks/Sparkle.framework"
key="$(cat "$root/scripts/sparkle.pub")"
[[ "$(printf '%s' "$key" | base64 -D | wc -c)" -eq 32 ]]
mkdir -p "$contents/Frameworks"
# The app is staged by the build script. Discard stale framework versions.
if [ -d "$fw" ]; then rm -rf "$fw"; fi
ditto "$sdk/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" "$fw"
cp "$sdk/LICENSE" "$contents/Resources/Sparkle-LICENSE"
# SwiftPM embeds a build-machine search path. Ship only portable paths.
edits=()
while IFS= read -r path; do
    case "$path" in
        /usr/lib/swift|@executable_path/../Frameworks) ;;
        *) edits+=(-delete_rpath "$path") ;;
    esac
done < <(otool -arch all -l "$exe" | awk '/cmd LC_RPATH/{getline;getline;print $2}' | sort -u)
if ! otool -l "$exe" | grep -F 'path @executable_path/../Frameworks ' >/dev/null; then
    edits+=(-add_rpath @executable_path/../Frameworks)
fi
if [ "${#edits[@]}" -gt 0 ]; then xcrun install_name_tool "${edits[@]}" "$exe"; fi
plutil -replace SUFeedURL -string "https://github.com/VN-Levie/$name/releases/latest/download/appcast.xml" "$plist"
plutil -replace SUPublicEDKey -string "$key" "$plist"
for option in SUEnableAutomaticChecks SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
    plutil -replace "$option" -bool YES "$plist"
done
for option in SUAllowsPackageUpdates SUAllowsAutomaticUpdates SUAutomaticallyUpdate SUSendProfileInfo; do
    plutil -replace "$option" -bool NO "$plist"
done
plutil -replace SUScheduledCheckInterval -integer 86400 "$plist"
# Sign from the inside out, preserving Sparkle's helper entitlements.
b="$fw/Versions/B"
for part in "$b"/XPCServices/*.xpc "$b/Autoupdate" "$b/Updater.app" "$fw"; do
    if [[ "$identity" == "-" ]]; then
        codesign --force --sign - --preserve-metadata=identifier,entitlements "$part"
    else
        codesign --force --sign "$identity" --options runtime --preserve-metadata=identifier,entitlements --timestamp=none "$part"
    fi
done
codesign --verify --strict --deep "$fw"
