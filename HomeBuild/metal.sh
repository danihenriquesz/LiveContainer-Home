#!/usr/bin/env bash
# Xcode 26+ distributes the Metal compiler as a separate Apple component.
# Only provision it on an ephemeral Codemagic worker that lacks it.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
compile_lens() {
    xcrun --sdk iphoneos metal -c LiveContainerSwiftUI/Views/AppList/LCHomeLens.metal -o "$tmp/lens.air" > "$tmp/check.log" 2>&1
}
missing_toolchain() {
    grep -iqE 'MetalToolchain|missing Metal Toolchain|unable to find utility "metal"' "$tmp/check.log"
}
if ! compile_lens; then
    if [[ -z "${CM_BUILD_ID:-}" ]] || ! missing_toolchain; then
        cat "$tmp/check.log" >&2
        exit 1
    fi
    xcodebuild -downloadComponent MetalToolchain
    # The component can finish downloading before xcrun sees the mounted
    # toolchain. Retry discovery only, never a shader compilation error.
    for attempt in 1 2 3 4 5 6; do
        xcrun --kill-cache
        if compile_lens; then break; fi
        if ! missing_toolchain || [[ "$attempt" == 6 ]]; then
            cat "$tmp/check.log" >&2
            exit 1
        fi
        sleep 4
    done
fi
test -s "$tmp/lens.air"
echo "Checked Home refraction shader"
