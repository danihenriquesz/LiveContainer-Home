"""Check the Home catalog, then exercise the package checks with in-memory fixtures."""
from io import BytesIO
from pathlib import Path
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
assert set(identifiers.findall(profiles)) == set(identifiers.findall(runtime))
print("OK: device profile identifiers match")

views = Path("LiveContainerSwiftUI/Views")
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
