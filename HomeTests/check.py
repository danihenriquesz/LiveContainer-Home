"""Check the Home catalog, then exercise the package checks with in-memory fixtures."""
from io import BytesIO
from pathlib import Path
import hashlib
import json
import plistlib
import re
import struct
import sys
import zipfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "HomeBuild"))
from verify import ARM64, ESSENTIAL, ROOT, SIDESTORE, verify

catalog = json.loads(Path("Resources/Localizable.xcstrings").read_text())["strings"]
sources = "\n".join(f.read_text() for f in Path("LiveContainerSwiftUI").rglob("*.swift"))
home = set(re.findall(r'"(lc\.home\.\w+)"', sources))
home.update("lc.home." + s for s in "tide dusk forest midnight photo sources style list settings".split())
assert home == {key for key in catalog if key.startswith("lc.home.")}
for key in home:
    for locale in ("en", "pt-PT", "pt-BR"):
        assert catalog[key]["localizations"][locale]["stringUnit"]["value"].strip(), (key, locale)
print(f"OK: {len(home)} launcher strings in three languages")


profiles = Path("LiveContainerSwiftUI/Models/LCDeviceProfile.swift").read_text()
runtime = Path("LiveContainer/LCDeviceModel.h").read_text()
identifiers = re.compile(r'"(iPhone\d+,\d+)"')
catalog_codes = identifiers.findall(profiles)
assert len(catalog_codes) == len(set(catalog_codes)) == 27
test_profiles = Path("HomeTests/model.c").read_text().split("profiles[] = {", 1)[1].split("};", 1)[0]
assert set(catalog_codes) == set(identifiers.findall(runtime)) == set(identifiers.findall(test_profiles))
assert "LCDeviceModelIdentifier" in profiles and "LCDeviceModelIdentifier" in Path("LiveContainer/LCBootstrap.m").read_text()
print("OK: device profile identifiers match")

views = Path("LiveContainerSwiftUI/Views")
# This profile-only pre-release must preserve the tested 1.1.1 launcher.
navigation_111 = {
    "LCTabView.swift": "00346adc9edf462cb9091f135ce01ebb038f70136cda4b6012e27db69d433b73",
    "AppList/LCHomeView.swift": "e3d8971adc6156e9122141d4eeee3984836accbb06b0e2448ea447ba025f1392",
    "AppList/LCHomeLayout.swift": "c7d25d1e2da2e89805a54742031524d0feb71cc16b4c03966c8d973965a08368",
    "AppList/LCAppListView.swift": "9f7cfb54d00b382f0f23a5f5bdb9ad9b0949876ab7a938c8501f9eb3764ffcb2",
}
for name, digest in navigation_111.items():
    assert hashlib.sha256((views / name).read_bytes()).hexdigest() == digest, name
print("OK: Home 1.1.1 navigation files are byte-identical")
tabs = (views / "LCTabView.swift").read_text()
home_view = (views / "AppList/LCHomeView.swift").read_text()
assert "TabView(selection: $page)" in home_view and ".tabViewStyle(.page(" in home_view
for removed in ("LCHomePager", "LCNavigationRefresh", "UIUpdateLink", "CADisplayLink", "preferredFrameRateRange"):
    assert removed not in tabs + home_view, removed
print("OK: Home 1.0.0 paging and system-managed refresh")


def fixture(store, missing=None, home=True):
    data = BytesIO()
    info = {"CFBundleExecutable": "LiveContainer", "CFBundleVersion": "test"}
    with zipfile.ZipFile(data, "w") as archive:
        if store:
            info["CFBundleURLTypes"] = [{"CFBundleURLSchemes": ["sidestore"]}]
            archive.writestr(ROOT + "Frameworks/SideStoreApp.framework/LCAppInfo.plist", plistlib.dumps({}))
        archive.writestr(ROOT + "Info.plist", plistlib.dumps(info))
        archive.writestr(ROOT + "en.lproj/Localizable.strings", plistlib.dumps({"lc.home.title": "Home"}))
        for entry in ESSENTIAL + (SIDESTORE if store else ()):
            if entry == missing:
                continue
            data_header = struct.pack("<II", 0xFEEDFACF, ARM64)
            if home and entry.endswith("/LiveContainerSwiftUI"):
                data_header += b"LCHomeWallpaper.jpg"
            archive.writestr(ROOT + entry, data_header)
            if ".appex/" in entry:
                parent, name = entry.rsplit("/", 1)
                archive.writestr(ROOT + parent + "/Info.plist", plistlib.dumps({"CFBundleExecutable": name}))
    data.seek(0)
    return data


for store in (False, True):
    assert verify(fixture(store), store) == "test"
    try:
        verify(fixture(store, home=False), store)
    except ValueError as error:
        assert "Missing compiled Home launcher" in str(error)
    else:
        raise AssertionError("Validation accepted an unmodified launcher")
    for missing in ESSENTIAL + (SIDESTORE if store else ()):
        try:
            verify(fixture(store, missing), store)
        except (KeyError, ValueError):
            continue
        raise AssertionError(f"Validation missed absent {missing}")
    try:
        verify(fixture(not store), store)
    except (KeyError, ValueError):
        continue
    raise AssertionError("Validation accepted wrong variant")
print("OK: package checker rejects missing components and mixed-up variants (synthetic fixtures)")
