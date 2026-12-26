#!/usr/bin/env bash
# Build the isolated launcher with the same Swift files as the device target.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
output="$PWD/SimulatorChecks"
mkdir -p "$output"
src=LiveContainerSwiftUI/Views/AppList
cp "$src"/LCHomeLens.metal LiveContainer/LCFramePacing.{h,m} HomeTests/Simulator/FrameCheck.{h,m} "$work"
cp "$src"/LCHomeWidget*.swift "$work"
cp "$src"/LCHome{Layout,PageMotion,PageControl,PageTrack,Surface,Lens,View,Wallpaper,FolderView,Drag,Appearance,AppearanceStore,HostAppearance}.swift "$src"/LCAppBanner/LCHomeIcon.swift HomeTests/Simulator/*.swift "$work"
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
# A new simulator can block the second keyboard presentation with the
# QuickPath onboarding sheet. Keep the software keyboard and real text input.
xcrun simctl spawn "$phone" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool YES
bundle=org.example.HomeCheck.Launcher
xcrun simctl ui "$phone" appearance dark
test -s Products/Build/Products/Debug-iphonesimulator/Launcher.app/default.metallib
xcrun simctl install "$phone" Products/Build/Products/Debug-iphonesimulator/Launcher.app
# Use the live simulator console as the readiness signal. The disposable
# host does not need write access to Documents to display the preview.
xcrun simctl launch --console "$phone" "$bundle" -preview > preview.log 2>&1 &
previewpid=$!
for _ in {1..60}; do
    if grep -q 'Launcher folder preview ready' preview.log || ! kill -0 "$previewpid" 2>/dev/null; then break; fi
    sleep 1
done
if ! grep -q 'Launcher folder preview ready' preview.log; then
    tail -25 preview.log | cut -c1-400
    echo "No preview signal. The dedicated folder and window tests run below."
fi
xcrun simctl io "$phone" screenshot "$output/Preview.png"
xcrun simctl terminate "$phone" "$bundle" || true

# A focused run is useful when changing the paging or compositing path.
# Default runs still exercise the entire launcher test suite.
case "${HOME_TEST_SCOPE:-}" in
    keyboard) tests=(AppAppearance GlassChoice) ;;
    overlays) tests=(DockAndPageControl PullToSearch WindowZoom) ;;
    folders) tests=(AddToFolder DockMinusOnlyUnpins EditInsideFolder EmptySpaceEditing FastFolderDrop
                   FolderMemberOrder FolderPages FramePreferencesInTwoWindows GroupApps LiveVacancy
                   HeldMenuIntoDrag MoveWholeFolder OffsetGripIntoFolder PullOutAndPlace RenameAndReturn StationaryMenu TitleClearWhileEditing PullToSearch WindowZoom) ;;
    coast) tests=(FlickAndReturn FramePreferencesInTwoWindows GlassFourPageScrub GlassSwipe
                  PhotoResume PhotoPageRoundTrip DropOnLastCommand StationaryMenu) ;;
    motion) tests=(BarScrubbing FramePreferencesInTwoWindows GlassFourPageScrub GlassSwipe
                   GlassTransmission PhotoResume PhotoPageRoundTrip PresetAfterPhoto DropOnLastCommand FlickAndReturn) ;;
    *) tests=() ;;
esac
if (( ${#tests[@]} )); then
    for test in "${tests[@]}"; do
        args+=("-only-testing:LauncherTests/LauncherTests/test$test")
    done
fi
for attempt in 1 2; do
    set +e
    xcodebuild test-without-building "${args[@]}" -parallel-testing-enabled NO \
        -resultBundlePath Result.xcresult 2>&1 | tee smoke.log | \
        awk '/[Ee]rror:|Test Case |Test Suite |Testing failed|Executed [0-9]|TEST (FAILED|SUCCEEDED)/ {print substr($0,1,400); fflush()}'
    result=${PIPESTATUS[0]}
    set -e
    # A cold simulator can fail to initialize XCTest's accessibility
    # service. Reboot once only if no test has even started.
    if [[ $result == 0 || $attempt == 2 ]] || grep -q 'Test Case .* started' smoke.log ||
       ! grep -q 'Timed out waiting for AX loaded notification' smoke.log; then
        break
    fi
    echo "Accessibility service failed before the first case. Rebooting the simulator once."
    mv smoke.log smoke-startup.log
    if [[ -d Result.xcresult ]]; then mv Result.xcresult Startup.xcresult; fi
    xcrun simctl shutdown "$phone"
    xcrun simctl bootstatus "$phone" -b > reboot.log 2>&1
    xcrun simctl ui "$phone" appearance dark
done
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
