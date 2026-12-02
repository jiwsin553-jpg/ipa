#!/usr/bin/env bash
#
# Gera um .ipa assinado em um Mac com Xcode + conta Apple Developer.
#
# Uso:
#   TEAM_ID=ABCDE12345 bash tools/build_ipa.sh
#   TEAM_ID=ABCDE12345 METHOD=ad-hoc bash tools/build_ipa.sh
#
# METHOD aceita: development, ad-hoc, app-store, enterprise.
set -euo pipefail

cd "$(dirname "$0")/.."

: "${TEAM_ID:?Defina TEAM_ID. Ex.: TEAM_ID=ABCDE12345 bash tools/build_ipa.sh}"
METHOD="${METHOD:-development}"

xcodebuild -version

rm -rf build/ipa build/BznWater.xcarchive
mkdir -p build

xcodebuild archive \
  -project BznWater.xcodeproj \
  -scheme BznWater \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/BznWater.xcarchive \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  -allowProvisioningUpdates

PLIST="build/ExportOptions.plist"
cp ExportOptions.plist "$PLIST"

/usr/libexec/PlistBuddy -c "Set :teamID $TEAM_ID" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :method $METHOD" "$PLIST"

xcodebuild -exportArchive \
  -archivePath build/BznWater.xcarchive \
  -exportPath build/ipa \
  -exportOptionsPlist "$PLIST" \
  -allowProvisioningUpdates

echo
echo "IPA gerado:"
find build/ipa -name '*.ipa' -maxdepth 1 -print
