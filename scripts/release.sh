#!/bin/bash
# Builds FlowState, signs it with Developer ID, notarizes it and packages a DMG into dist/.
# Usage: scripts/release.sh
# Override with NOTARY_PROFILE=<keychain profile> or TEAM_ID=<team>.
set -euo pipefail

cd "$(dirname "$0")/.."
NOTARY_PROFILE="${NOTARY_PROFILE:-flowstate-notary}"
TEAM_ID="${TEAM_ID:-G564BU9ZS9}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

notarize() {
    local result="$WORK/notary.plist" id status
    xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait \
        --output-format plist > "$result"
    id="$(/usr/libexec/PlistBuddy -c 'Print id' "$result")"
    status="$(/usr/libexec/PlistBuddy -c 'Print status' "$result")"
    echo "Notarization $status (id $id)"
    if [ "$status" != "Accepted" ]; then
        xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE"
        exit 1
    fi
}

echo "==> Archiving"
xcodebuild archive -quiet \
    -project FlowState.xcodeproj -scheme FlowState -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$WORK/dd" -archivePath "$WORK/FlowState.xcarchive" \
    DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Developer ID Application"

echo "==> Exporting with Developer ID"
cat > "$WORK/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>teamID</key><string>$TEAM_ID</string>
    <key>signingStyle</key><string>manual</string>
    <key>signingCertificate</key><string>Developer ID Application</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -quiet -archivePath "$WORK/FlowState.xcarchive" \
    -exportPath "$WORK/export" -exportOptionsPlist "$WORK/export.plist"

APP="$WORK/export/FlowState.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="dist/FlowState-$VERSION.dmg"

echo "==> Notarizing the app"
ditto -c -k --keepParent "$APP" "$WORK/FlowState.zip"
notarize "$WORK/FlowState.zip"
xcrun stapler staple "$APP"

echo "==> Creating $DMG"
mkdir -p "$WORK/dmg" dist
ditto "$APP" "$WORK/dmg/FlowState.app"
ln -s /Applications "$WORK/dmg/Applications"
hdiutil create -quiet -volname FlowState -srcfolder "$WORK/dmg" -format UDZO "$WORK/FlowState.dmg"
codesign --sign "Developer ID Application" --timestamp "$WORK/FlowState.dmg"

echo "==> Notarizing the DMG"
notarize "$WORK/FlowState.dmg"
xcrun stapler staple "$WORK/FlowState.dmg"
mv -f "$WORK/FlowState.dmg" "$DMG"

echo "==> Done: $DMG"
