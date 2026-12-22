#!/usr/bin/env bash
# Keep the optional SideStore components at the exact Home 1.1.2 release.
# All LiveContainer executables and extensions come from the current archive.
set -euo pipefail
mkdir tmp
mv "$archive_path.xcarchive/Products/Applications" Payload
app=Payload/LiveContainer.app
mv "$app/Frameworks/SideStoreSupport.framework" tmp/
zip -qry "$scheme.ipa" Payload -x '*/.DS_Store' '*/._*'
mv tmp/SideStoreSupport.framework "$app/Frameworks/"

curl --fail --silent --show-error --location --retry 3 --max-time 120 \
    'https://github.com/danihenriquesz/LiveContainer-Home/releases/download/home-v1.1.2/LiveContainer-Home%2BSideStore.ipa' \
    -o tmp/store.ipa
echo '00c8fff8fd8f8830e1f335ba1b73674e2ed76e73e0495419ff5ce233d363de25  tmp/store.ipa' | shasum -a 256 -c -
unzip -oq tmp/store.ipa "$app/Frameworks/SideStoreApp.framework/*" "$app/PlugIns/LiveWidgetExtension.appex/*" \
    "$app/Metadata.appintents/*" "$app/Intents.intentdefinition" "$app/ViewApp.intentdefinition"
python3 - <<'PY'
from pathlib import Path
import plistlib
import zipfile

app = Path("Payload/LiveContainer.app")
with zipfile.ZipFile("tmp/store.ipa") as store:
    info = app / "Info.plist"
    current = plistlib.loads(info.read_bytes())
    original = plistlib.loads(store.read(str(info)))
    for key in ("ALTAppGroups", "CFBundleURLTypes", "INIntentsSupported", "NSUserActivityTypes"):
        current[key] = original[key]
    info.write_bytes(plistlib.dumps(current, fmt=plistlib.FMT_BINARY))
    settings = app / "Settings.bundle/Root.plist"
    current = plistlib.loads(settings.read_bytes())
    original = plistlib.loads(store.read(str(settings)))
    toggle = next(item for item in original["PreferenceSpecifiers"] if item.get("Key") == "LCOpenSideStore")
    current["PreferenceSpecifiers"].insert(3, toggle)
    settings.write_bytes(plistlib.dumps(current))
PY
zip -qry "$scheme+SideStore.ipa" Payload -x '*/.DS_Store' '*/._*'
