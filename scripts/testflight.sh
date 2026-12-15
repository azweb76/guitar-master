#!/bin/zsh
# Archive Guitar Master and upload it to App Store Connect for TestFlight. Needs: the paid team
# signed in under Xcode → Settings → Accounts, and the app created in App Store Connect with
# bundle ID com.danclayton.GuitarMaster. Xcode bumps the build number on upload.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
OUT="${TMPDIR:-/tmp}/GuitarMaster-testflight"
ARCHIVE="$OUT/GuitarMaster.xcarchive"
rm -rf "$OUT"; mkdir -p "$OUT"

xcodebuild archive \
  -project GuitarMaster.xcodeproj -scheme GuitarMaster -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist docs/app-store/ExportOptions.plist \
  -allowProvisioningUpdates

echo "Uploaded. The build shows in App Store Connect → TestFlight after processing (usually 5–30 min)."
