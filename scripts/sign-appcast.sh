#!/bin/bash
# Produce a single signed, version-specific enclosure for releases/latest.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
signer="$root/.build/naht-release-signer"
if [ ! -x "$signer" ] || [ "$root/scripts/ReleaseSigner.swift" -nt "$signer" ]; then
    identity="${NAHTSOFT_RELEASE_IDENTITY:-$(git -C "$root" config --local --get nahtsoft.releaseIdentity || true)}"
    if [[ -z "$identity" ]] && security find-identity -v -p codesigning | grep -F '"NahtKey Local Development"' >/dev/null; then
        identity="NahtKey Local Development"
    fi
    : "${identity:?Set NAHTSOFT_RELEASE_IDENTITY to the signing identity of the local publisher.}"
    swiftc -O "$root/scripts/ReleaseSigner.swift" -o "$signer"
    codesign --force --sign "$identity" --identifier vn.nahtsoft.release-signer --options runtime --timestamp=none "$signer"
fi
codesign --verify --strict "$signer"
archive="$1"
name="$(basename "$archive" | cut -d- -f1)"
out="$(dirname "$archive")/appcast.xml"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
ditto -x -k "$archive" "$work"
app="$work/$name.app"
codesign --verify --strict --deep "$app"
plist="$app/Contents/Info.plist"
get() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
version="$(get CFBundleShortVersionString)"
build="$(get CFBundleVersion)"
id="$(get CFBundleIdentifier)"
min="$(get LSMinimumSystemVersion)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[0-9]+$ ]]
test "$(get SUFeedURL)" = "https://github.com/VN-Levie/$name/releases/latest/download/appcast.xml"
test "$(get SUPublicEDKey)" = "$(cat "$root/scripts/sparkle.pub")"
test "$(get SURequireSignedFeed)" = true
test "$(get SUAllowsPackageUpdates)" = false
test "$id" = "vip.melab.nahtsoft.paint"
case "$min" in *.*.*) ;; *) min="$min.0";; esac
hardware=""
if [ "$(lipo -archs "$app/Contents/MacOS/$name")" = arm64 ]; then
    hardware='<sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>'
fi
sig="$("$signer" archive "$id" "$root/scripts/sparkle.pub" "$archive")"
url="https://github.com/VN-Levie/$name/releases/download/v$version/$(basename "$archive")"
cat > "$work/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$name</title>
    <sparkle:bundleIdentifier>$id</sparkle:bundleIdentifier>
    <item>
      <title>$name $version</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$min</sparkle:minimumSystemVersion>
      $hardware
      <enclosure url="$url" type="application/octet-stream" length="$(stat -f %z "$archive")" sparkle:edSignature="$sig"/>
    </item>
  </channel>
</rss>
XML
"$signer" feed "$id" "$root/scripts/sparkle.pub" "$work/appcast.xml"
swift "$root/scripts/verify-update.swift" "$root/scripts/sparkle.pub" "$work/appcast.xml" "$archive"
xmllint --noout --nonet "$work/appcast.xml"
mv "$work/appcast.xml" "$out"
echo "$out"
