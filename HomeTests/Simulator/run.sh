#!/usr/bin/env bash
# Build the isolated launcher with the same Swift files as the device target.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
output="$PWD/SimulatorChecks"
mkdir -p "$output"
src=LiveContainerSwiftUI/Views/AppList
cp "$src"/LCHome{Layout,View,Wallpaper,FolderView,Drag}.swift "$src"/LCAppBanner/LCHomeIcon.swift HomeTests/Simulator/*.swift "$work"
(
  cd "$work"
  xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 5 \
      -target "$(uname -m)-apple-ios16.0-simulator" Launcher.swift LCHome*.swift
)
echo "Checked launcher against the simulator SDK"
cp HomeTests/Simulator/fixture.py "$work"
phone=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
data=json.load(sys.stdin)["devices"]
available=[(platform,device) for platform,devices in data.items() if "iOS-" in platform for device in devices if "iPhone" in device["name"]]
assert available, "No available iPhone simulator"
print(max(available,key=lambda pair: (int(pair[0].split("iOS-")[1].split("-")[0]), "Pro Max" in pair[1]["name"], pair[1]["name"]))[1]["udid"])')
echo "Testing the launcher on $phone"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO
xcrun simctl boot "$phone" || true
cd "$work"
python3 fixture.py
result=0
xcodebuild test -scheme Launcher -project Smoke.xcodeproj -destination "id=$phone" \
    -parallel-testing-enabled NO -resultBundlePath Result.xcresult -derivedDataPath Products \
    COMPILER_INDEX_STORE_ENABLE=NO > smoke.log 2>&1 || result=$?
grep -Ei 'error:|test case |test suite |testing failed|executed [0-9]|TEST (FAILED|SUCCEEDED)' smoke.log | cut -c1-400 | tail -65 || true
if [[ $result != 0 ]]; then tail -20 smoke.log | cut -c1-350; fi
if [[ -d Result.xcresult ]]; then
    xcrun xcresulttool export attachments --path Result.xcresult --output-path "$output" >/dev/null || true
fi
exit "$result"
