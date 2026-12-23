#!/usr/bin/env bash
# Xcode 26+ distributes the Metal compiler as a separate Apple component.
# Only provision it on an ephemeral Codemagic worker that lacks it.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
compile_lens() {
    xcrun --sdk iphoneos metal -c LiveContainerSwiftUI/Views/AppList/LCHomeLens.metal -o "$tmp/lens.air"
}
if ! compile_lens > "$tmp/check.log" 2>&1; then
    cat "$tmp/check.log"
    if [[ -n "${CM_BUILD_ID:-}" ]] && grep -iqE 'MetalToolchain|missing Metal Toolchain|unable to find utility "metal"' "$tmp/check.log"; then
        xcodebuild -downloadComponent MetalToolchain
        compile_lens
    else
        exit 1
    fi
fi
echo "Checked Home refraction shader"
