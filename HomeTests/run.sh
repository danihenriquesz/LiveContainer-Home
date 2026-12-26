#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 5 -O -warnings-as-errors LiveContainerSwiftUI/Views/AppList/LCHomeLayout.swift \
    LiveContainerSwiftUI/Views/AppList/LCHomeWidgetLayout.swift \
    LiveContainerSwiftUI/Views/AppList/LCHomePageMotion.swift \
    LiveContainerSwiftUI/Views/AppList/LCHomeAppearanceStore.swift \
    LiveContainerSwiftUI/MultitaskSupport/LCHostSessions.swift \
    LiveContainerSwiftUI/Models/LCDeviceProfile.swift HomeTests/main.swift -o "$work/home-tests"
"$work/home-tests"
cc -std=gnu11 -Wall -Wextra -Werror HomeTests/model.c -o "$work/model-tests"
"$work/model-tests"
cc -std=gnu11 -Wall -Wextra -Werror HomeTests/session.c -o "$work/session-tests"
"$work/session-tests"
cc -std=gnu11 -Wall -Wextra -Werror HomeTests/refresh.c -o "$work/refresh-tests"
"$work/refresh-tests"
(
    if [[ $(uname -s) == Darwin ]]; then
        SDKROOT=$(xcrun --sdk iphoneos --show-sdk-path)
        export SDKROOT
    fi
    find LiveContainerSwiftUI -type f -name '*.swift' -print0 | xargs -0 swiftc -frontend -parse -target arm64-apple-ios15.0
)
python3 HomeTests/check.py
