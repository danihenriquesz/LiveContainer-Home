#!/usr/bin/env bash
# Verify the app and embedded targets without a signing account or device.
set -euo pipefail
cd "${1:-$(dirname "$0")/..}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode_26.3.app ]]; then
    export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
fi
xcodebuild -version
echo "iOS SDK $(xcrun --sdk iphoneos --show-sdk-version)"
# A generic iOS destination selects the architecture. Do not pass -arch too.
if ! xcodebuild clean build -project LiveContainer.xcodeproj -scheme LiveContainer \
    -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath "$work/DerivedData" -onlyUsePackageVersionsFromResolvedFile \
    CODE_SIGNING_ALLOWED=NO >"$work/build.log" 2>&1; then
    grep -E 'error:|undefined symbols|Undefined symbols|failed with|BUILD FAILED|CLEAN FAILED' "$work/build.log" | cut -c1-650 || true
    tail -40 "$work/build.log" | cut -c1-650
    exit 1
fi
grep -E 'CLEAN SUCCEEDED|BUILD SUCCEEDED' "$work/build.log"
echo "Warnings by source (unique diagnostics)"
grep 'warning:' "$work/build.log" | sort -u | cut -c1-420 || true
app="$work/DerivedData/Build/Products/Release-iphoneos/LiveContainer.app"
for executable in LiveContainer Frameworks/LiveContainerShared.framework/LiveContainerShared \
    Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI \
    PlugIns/LiveProcess.appex/LiveProcess PlugIns/LaunchAppExtension.appex/LaunchAppExtension \
    PlugIns/ShareExtension.appex/ShareExtension; do
    test -s "$app/$executable"
    xcrun lipo "$app/$executable" -verify_arch arm64
    echo "OK: $executable (arm64)"
done
