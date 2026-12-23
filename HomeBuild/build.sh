#!/usr/bin/env bash
# Run in a fresh checkout on a macOS worker. No App Store upload.
set -euo pipefail
cd "$(dirname "$0")/.."
export scheme=LiveContainer
export archive_path=archive
test -s litehook/src/litehook.c
for target in Payload archive.xcarchive dist LiveContainer.ipa; do
    if [[ -e "$target" ]]; then
        echo "Use a clean checkout. Existing output at $target" >&2
        exit 1
    fi
done
bash HomeTests/run.sh
xcodebuild -version
bash HomeBuild/metal.sh
xcodebuild clean archive -archivePath "$archive_path" -scheme "$scheme" \
    -project LiveContainer.xcodeproj -destination 'generic/platform=iOS' -configuration Release \
    -onlyUsePackageVersionsFromResolvedFile
bash HomeBuild/package-home.sh
python3 HomeBuild/verify.py "$scheme.ipa"
mkdir dist
mv "$scheme.ipa" dist/LiveContainer-Home.ipa
python3 HomeBuild/source.py dist/LiveContainer-Home-Source.zip
(
    cd dist
    shasum -a 256 LiveContainer-Home.ipa LiveContainer-Home-Source.zip > SHA256SUMS
    shasum -a 256 --check SHA256SUMS
)
