#!/bin/sh
# Copies the chart database from the iOS Simulator into the app, so the app
# ships with those charts preloaded.
#
# 1. In the simulator, open KayakAssist > Charts and let your areas finish downloading.
# 2. Run from the project folder:  sh scripts/export-charts.sh
# 3. Run xcodegen, then build. First launch loads the charts with no download.
set -e

BUNDLE_ID="com.alansdavis.KayakAssist"
DEST="KayakAssist/Resources/Charts/preloaded-charts.db"
DEVICES="$HOME/Library/Developer/CoreSimulator/Devices"

# Find the simulator app container that belongs to KayakAssist (newest first).
CONTAINER=""
for meta in $(ls -t "$DEVICES"/*/data/Containers/Data/Application/*/.com.apple.mobile_container_manager.metadata.plist 2>/dev/null); do
  if plutil -p "$meta" 2>/dev/null | grep -q "\"$BUNDLE_ID\""; then
    CONTAINER=$(dirname "$meta")
    break
  fi
done
[ -n "$CONTAINER" ] || { echo "KayakAssist not found in any simulator. Run it in the simulator first."; exit 1; }

DB=$(find "$CONTAINER/Library" -name "cache.db" -size +1k 2>/dev/null | head -n 1)
[ -n "$DB" ] || { echo "No chart database found. Download an area in the Charts tab first."; exit 1; }

mkdir -p "$(dirname "$DEST")"
cp "$DB" "$DEST"
echo "Copied $(du -h "$DEST" | cut -f1) of charts to $DEST"
echo "Now run: xcodegen   then build in Xcode."
