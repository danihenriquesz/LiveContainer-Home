#!/usr/bin/env bash
# Run in a fresh checkout on a macOS worker. No App Store upload.
set -euo pipefail
cd "$(dirname "$0")/.."
export scheme=LiveContainer
export archive_path=archive
test -s litehook/src/litehook.c
for target in Payload tmp archive.xcarchive dist LiveContainer.ipa LiveContainer+SideStore.ipa; do
    if [[ -e "$target" ]]; then
        echo "Use a clean checkout. Existing output at $target" >&2
        exit 1
    fi
done
bash HomeTests/run.sh
xcodebuild -version
xcodebuild clean archive -archivePath "$archive_path" -scheme "$scheme" \
    -project LiveContainer.xcodeproj -destination 'generic/platform=iOS' -configuration Release \
    -onlyUsePackageVersionsFromResolvedFile
# The upstream packaging script expects wget and Homebrew on macOS.
if ! command -v wget >/dev/null; then brew install wget; fi
sh .github/build_github.sh
python3 HomeBuild/verify.py "$scheme.ipa" "$scheme+SideStore.ipa"
mkdir dist
mv "$scheme.ipa" dist/LiveContainer-Home.ipa
mv "$scheme+SideStore.ipa" dist/LiveContainer-Home+SideStore.ipa
python3 HomeBuild/source.py dist/LiveContainer-Home-Source.zip
(
    cd dist
    shasum -a 256 LiveContainer-Home.ipa LiveContainer-Home+SideStore.ipa LiveContainer-Home-Source.zip > SHA256SUMS
    shasum -a 256 --check SHA256SUMS
)
