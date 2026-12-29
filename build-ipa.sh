#!/bin/sh
set -eu
TEAM_ID="${1:-}"
BUNDLE_ID="${2:-com.heru.musehub}"
[ -n "$TEAM_ID" ] || { echo "Usage: $0 TEAM_ID [BUNDLE_ID]" >&2; exit 2; }
xcodebuild -project MuseHub.xcodeproj -scheme MuseHub -configuration Release -destination 'generic/platform=iOS' DEVELOPMENT_TEAM="$TEAM_ID" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" -archivePath build/MuseHub.xcarchive archive
mkdir -p build/export
cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>method</key><string>development</string><key>teamID</key><string>$TEAM_ID</string></dict></plist>
PLIST
xcodebuild -exportArchive -archivePath build/MuseHub.xcarchive -exportOptionsPlist build/ExportOptions.plist -exportPath build/export
echo "IPA dibuat di build/export/"
