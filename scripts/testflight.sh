#!/bin/bash
# Archive, sign and upload PositiveFinger to TestFlight.
# Usage: scripts/testflight.sh [export|upload]   (default: export = build .ipa only)
# The archive is built unsigned and ad-hoc signed with the entitlements files so that
# App Groups survive the cloud-managed App Store re-signing during export.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="${1:-export}"
TEAM=R26U2927DN
ARCHIVE=build/PositiveFinger.xcarchive
OUT=build/$DEST
rm -rf "$ARCHIVE" "$OUT"
xcodebuild archive -project PositiveFinger.xcodeproj -scheme PositiveFinger -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" CODE_SIGNING_ALLOWED=NO -quiet
APP="$ARCHIVE/Products/Applications/PositiveFinger.app"
# Every extension (keyboard, widget, ...) is signed with <Name>/<Name>.entitlements.
for EXT in "$APP"/PlugIns/*.appex; do
  NAME=$(basename "$EXT" .appex)
  ENT="$NAME/$NAME.entitlements"
  [ -f "$ENT" ] || { echo "Missing entitlements file: $ENT" >&2; exit 1; }
  codesign -f -s - --entitlements "$ENT" "$EXT"
done
codesign -f -s - --entitlements PositiveFinger/PositiveFinger.entitlements "$APP"
OPTS=$(mktemp -t exportopts).plist
cat > "$OPTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$DEST</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$TEAM</string>
<key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT" -exportOptionsPlist "$OPTS" -allowProvisioningUpdates
echo "Build: $(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleVersion' "$ARCHIVE/Info.plist")"
