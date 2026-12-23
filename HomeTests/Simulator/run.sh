#!/usr/bin/env bash
# Build the isolated launcher with the same Swift files as the device target.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
output="$PWD/SimulatorChecks"
mkdir -p "$output"
src=LiveContainerSwiftUI/Views/AppList
cp "$src"/LCHomeLens.metal LiveContainer/LCFramePacing.{h,m} HomeTests/Simulator/FrameCheck.{h,m} "$work"
cp "$src"/LCHome{Layout,PageMotion,PageControl,Surface,Lens,View,Wallpaper,FolderView,Drag,Appearance,AppearanceStore,HostAppearance}.swift "$src"/LCAppBanner/LCHomeIcon.swift HomeTests/Simulator/*.swift "$work"
(
  cd "$work"
  xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 5 \
      -target "$(uname -m)-apple-ios16.0-simulator" -import-objc-header FrameCheck.h Launcher.swift LCHome*.swift
)
echo "Checked launcher against the simulator SDK"
bash HomeBuild/metal.sh
cp HomeTests/Simulator/fixture.py "$src/HomeAppearance.xcstrings" "$work"
cp Resources/AppIcon{Classic,Grey}60x60@2x.png "$work/"
mkdir "$work/Assets.xcassets"
cp -R Resources/Assets.xcassets/{Contents.json,AppIcon*.appiconset} "$work/Assets.xcassets/"
phone=$(xcrun simctl list devices available -j | python3 -c '
import json,os,sys
data=json.load(sys.stdin)["devices"]
available=[(platform,device) for platform,devices in data.items() if "iOS-" in platform for device in devices if "iPhone" in device["name"]]
major = os.environ.get("HOME_TEST_IOS")
if major:
    available = [pair for pair in available if ("iOS-" + major + "-") in pair[0]]
assert available, f"No available iPhone simulator for {major}"
platform, device = max(available, key=lambda pair: ("iOS-18-5" in pair[0], "iOS-18" in pair[0], pair[1]["name"]=="iPhone 16e", pair[1]["name"]=="iPhone 16", pair[0], pair[1]["name"]))
print(platform, device["name"], file=sys.stderr)
print(device["udid"])')
echo "Testing the launcher on $phone"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO
cd "$work"
xcrun simctl bootstatus "$phone" -b > boot.log 2>&1 &
bootpid=$!
python3 fixture.py
args=(-scheme Launcher -project Smoke.xcodeproj -destination "id=$phone" -derivedDataPath Products)
if ! xcodebuild build-for-testing "${args[@]}" COMPILER_INDEX_STORE_ENABLE=NO > build.log 2>&1; then
    grep -Ei 'error:|failed' build.log | cut -c1-400 | tail -25
    exit 1
fi
wait "$bootpid" || { tail -10 boot.log; exit 1; }
bundle=org.example.HomeCheck.Launcher
xcrun simctl ui "$phone" appearance dark
test -s Products/Build/Products/Debug-iphonesimulator/Launcher.app/default.metallib
xcrun simctl install "$phone" Products/Build/Products/Debug-iphonesimulator/Launcher.app
data=$(xcrun simctl get_app_container "$phone" "$bundle" data)
test -d "$data" && rm -f "$data/Documents/preview.ready"
xcrun simctl launch --console "$phone" "$bundle" -preview > preview.log 2>&1 &
previewpid=$!
for _ in {1..60}; do
    if [[ -f "$data/Documents/preview.ready" ]] || ! kill -0 "$previewpid" 2>/dev/null; then break; fi
    sleep 1
done
if [[ ! -f "$data/Documents/preview.ready" ]]; then
    cp preview.log "$output/preview.log"
    tail -60 preview.log | cut -c1-400
    # Simulator crash reports may appear shortly after the process exits.
    for _ in {1..15}; do
        if compgen -G "$HOME/Library/Logs/DiagnosticReports/Launcher*.ips" >/dev/null; then break; fi
        sleep 1
    done
    python3 - <<'REPORT'
from pathlib import Path
import json
reports = sorted((Path.home() / "Library/Logs/DiagnosticReports").glob("Launcher*.ips"), key=lambda f: f.stat().st_mtime)
if reports:
    crash = json.loads(reports[-1].read_text().split("\n", 1)[1])
    print("Test app crash", crash.get("exception"), crash.get("termination"))
    for item in crash["threads"][crash["faultingThread"]]["frames"][:16]:
        print(crash["usedImages"][item["imageIndex"]]["name"], item.get("symbol"), item.get("symbolLocation"))
REPORT
    echo "Simulator failed the window and folder preflight"
    exit 1
fi
grep FrameCheck preview.log || true
xcrun simctl io "$phone" screenshot "$output/Preview.png"
xcrun simctl terminate "$phone" "$bundle" || true

set +e
xcodebuild test-without-building "${args[@]}" -parallel-testing-enabled NO \
    -resultBundlePath Result.xcresult 2>&1 | tee smoke.log | \
    awk '/[Ee]rror:|Test Case |Test Suite |Testing failed|Executed [0-9]|TEST (FAILED|SUCCEEDED)/ {print substr($0,1,400); fflush()}'
result=${PIPESTATUS[0]}
set -e
if [[ $result != 0 ]]; then
    tail -20 smoke.log | cut -c1-350
    # Keep only the test host's diagnostic messages from this simulator.
    xcrun simctl spawn "$phone" log show --last 20m --style compact \
        --predicate 'process == "Launcher" AND (messageType == error OR messageType == fault)' \
        2>/dev/null | grep -Ei 'Launcher.swift|fatal error|precondition|terminating app|FrameCheck|UIUpdateLink|shader' \
        | tail -15 | cut -c1-350 || true
fi
if [[ -d Result.xcresult ]]; then
    xcrun xcresulttool export attachments --path Result.xcresult --output-path "$output/Tests" >/dev/null || true
fi
exit "$result"
