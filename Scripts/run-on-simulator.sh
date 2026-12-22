#!/bin/bash
# Builds the demo, runs both screens on a new Simulator device, takes a
# screenshot of each, and deletes the device. Usage: Scripts/run-on-simulator.sh
set -euo pipefail
cd "$(dirname "$0")/.."

RUNTIME=$(xcrun simctl list runtimes | grep -E '^iOS' | tail -1 | sed -E 's/.* - (com\.apple\.CoreSimulator\.SimRuntime\.[^ ]+).*/\1/')
DEVTYPE=$(xcrun simctl list devicetypes | grep -E '^iPhone [0-9]+ Pro \(' | sort -V | tail -1 | sed -E 's/.*\((com\.apple[^)]+)\).*/\1/')
echo "runtime: $RUNTIME"
echo "device type: $DEVTYPE"

xcodebuild -project Demo.xcodeproj -scheme Demo -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build | grep -E '^\*\* BUILD'
APP=build/Build/Products/Debug-iphonesimulator/Demo.app
BUNDLE=com.rajatslakhina.cryptoinventory.demo

UDID=$(xcrun simctl create "CryptoInventory-demo-$$" "$DEVTYPE" "$RUNTIME")
echo "simulator: $UDID"
trap 'xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true; xcrun simctl delete "$UDID"; echo "simulator deleted: $UDID"' EXIT

xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "09:41" --batteryState charged --batteryLevel 100 || true
xcrun simctl install "$UDID" "$APP"

DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
for screen in check priority; do
  MARKER="$DATA/Documents/rendered-$screen"
  rm -f "$MARKER"
  PID=$(xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -screen "$screen" | awk '{print $NF}')
  for _ in $(seq 1 60); do [[ -f "$MARKER" ]] && break; sleep 1; done
  [[ -f "$MARKER" ]] || { echo "screen $screen: no rendered marker after 60 s"; exit 1; }
  echo "screen $screen: rendered marker found"
  sleep 2  # let the list finish laying out before the screenshot
  SERVICES=$(xcrun simctl spawn "$UDID" launchctl list)
  if [[ "$SERVICES" == *"$BUNDLE"* ]]; then
    echo "screen $screen: process alive (pid $PID)"
  else
    echo "screen $screen: PROCESS NOT RUNNING"; exit 1
  fi
  xcrun simctl io "$UDID" screenshot "Demo/Screenshots/$screen.png" >/dev/null
  echo "screenshot: Demo/Screenshots/$screen.png $(md5 -q Demo/Screenshots/$screen.png)"
done
