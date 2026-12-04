#!/usr/bin/env bash
set -euo pipefail

app="$PWD/build/Build/Products/Release-iphoneos/KalIA.app"
out="$PWD/dist"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

test -f "$app/Info.plist"
test -f "$app/KalIA"
test "$(lipo -archs "$app/KalIA")" = 'arm64'
test "$(plutil -extract MinimumOSVersion raw "$app/Info.plist")" = '16.0'
test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = 'com.kal.ia'

mkdir -p "$stage/Payload" "$out"
ditto "$app" "$stage/Payload/KalIA.app"
(cd "$stage" && zip -qry KalIA.ipa Payload)
unzip -tq "$stage/KalIA.ipa"
test -n "$(unzip -Z -1 "$stage/KalIA.ipa" 'Payload/KalIA.app/KalIA')"
test -n "$(unzip -Z -1 "$stage/KalIA.ipa" 'Payload/KalIA.app/Info.plist')"
test -n "$(unzip -Z -1 "$stage/KalIA.ipa" 'Payload/KalIA.app/taco.json')"
mv "$stage/KalIA.ipa" "$out/KalIA.ipa"
ditto "$PWD/KalIA.xcodeproj" "$out/KalIA.xcodeproj"
