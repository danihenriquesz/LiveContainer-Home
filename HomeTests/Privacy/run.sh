#!/usr/bin/env bash
# No account, keys, device or traffic required.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc -std=gnu11 -Wall -Wextra -Werror HomeTests/Privacy/policy.c -o "$work/policy"
"$work/policy"
python3 HomeTests/Privacy/regression.py
if [[ $(uname -s) == Darwin ]]; then
    src=LiveContainer/Tweaks/Privacy
    xcrun --sdk macosx clang -fobjc-arc -fblocks -fmodules \
        -framework Security -framework Foundation -framework LocalAuthentication HomeTests/Privacy/runtime.m \
        "$src"/{LCHookEngine,LCProfileStore,LCFileIsolation,LCDeviceProfileManager}.m -o "$work/runtime"
    "$work/runtime"
else
    echo "SKIP: Foundation/Security adapter tests require an Apple SDK"
fi
