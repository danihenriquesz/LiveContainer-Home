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
# Retain the existing hash on the classic launcher after accounting for the
# new editor sheet and the two alias-aware searches. Keep unlock gates intact.
classic = (views / "AppList/LCAppListView.swift").read_text()
assert classic.count("app.matchesHomeSearch(searchContext.debouncedQuery)") == 2
original = classic.replace("    @State private var appearance: LCHomeEditTarget?\n", "").replace(
    "        .sheet(item: $appearance) { LCHomeAppEditor(target: $0) }\n", "").replace(
    """    func editAppearance(of model: LCAppModel) {
        appearance = LCHomeEditTarget(model)
    }

""", "").replace("app.matchesHomeSearch(searchContext.debouncedQuery)",
                   """app.appInfo.displayName().localizedCaseInsensitiveContains(searchContext.debouncedQuery) ||
                app.appInfo.bundleIdentifier()!.localizedCaseInsensitiveContains(searchContext.debouncedQuery)""")
assert hashlib.sha256(original.encode()).hexdigest() == "9f7cfb54d00b382f0f23a5f5bdb9ad9b0949876ab7a938c8501f9eb3764ffcb2"
print("OK: classic list and unlock flow unchanged outside appearance and search")
appearance = json.loads((views / "AppList/HomeAppearance.xcstrings").read_text())["strings"]
look_sources = (views / "AppList/LCHomeAppearance.swift").read_text() + (views / "AppList/LCHomeHostAppearance.swift").read_text()
look_sources += (views / "AppList/LCHomePageControl.swift").read_text() + (views / "AppList/LCHomeWallpaper.swift").read_text()
for key, fallback in re.findall(r'label\("(\w+)", "([^"]+)"\)', look_sources):
    entry = appearance[key]["localizations"]
    assert entry["en"]["stringUnit"]["value"] == fallback
    assert all(entry[locale]["stringUnit"]["value"].strip() for locale in ("pt-PT", "pt-BR"))
store = (views / "AppList/LCHomeAppearanceStore.swift").read_text()
editor = (views / "AppList/LCHomeAppearance.swift").read_text()
banner = (views / "AppList/LCAppBanner/LCAppBannerView.swift").read_text()
cache = Path("LiveContainerSwiftUI/Models/LCAppInfo.m").read_text().split("- (NSURL *)homeIconCacheDirectory", 1)[1].split("- (UIImage *)generateLiveContainerWrappedIcon", 1)[0]
assert ".applicationSupportDirectory" in editor
assert ".LCOriginalIcons" in cache and "stringByAppendingPathComponent" not in cache and "[self save]" not in cache
assert "appInfo.cachedColor" not in banner
for forbidden in [".bundlePath(", ".setBundlePath", "appInfo.save", "patchExecAndSign", "appInfo.remark", "clearIconCache", "LCPath."]:
    assert forbidden not in store + editor
print("OK: localized appearance UI, separate host files and original icon cache")
folder_strings = json.loads((views / "AppList/HomeFolders.xcstrings").read_text())["strings"]
for entry in folder_strings.values():
    for locale in ("en", "pt-PT", "pt-BR"):
        assert entry["localizations"][locale]["stringUnit"]["value"].strip()
print("OK: folder strings in three languages")
widget_strings = json.loads((views / "AppList/HomeWidgets.xcstrings").read_text())["strings"]
widget_ui = (views / "AppList/LCHomeWidgetFace.swift").read_text()
labels = dict(re.findall(r'label\("(\w+)", "([^"]+)"\)', widget_ui))
assert widget_strings.keys() == labels.keys()
for key, value in labels.items():
    translations = widget_strings[key]["localizations"]
    assert translations["en"]["stringUnit"]["value"] == value
    for locale in ("pt-PT", "pt-BR"):
        assert translations[locale]["stringUnit"]["value"].strip()
print(f"OK: {len(labels)} widget and search strings in three languages")
tabs = (views / "LCTabView.swift").read_text()
home_view = (views / "AppList/LCHomeView.swift").read_text()
assert "TabView(selection: $selection.page)" in home_view and ".tabViewStyle(.page(" in home_view
for removed in ("LCHomePager", "LCNavigationRefresh", "UIUpdateLink", "CADisplayLink", "preferredFrameRateRange"):
    assert removed not in tabs + home_view, removed
track = (views / "AppList/LCHomePageTrack.swift").read_text()
assert "LCHomePageTrack(source:" in home_view and "source.make(i).tag(i)" in home_view
assert "strip.layer.presentation()" in track and "move.preferredFrameRateRange" in track
assert "strip.layer.add(move" in track and "LCHomePageCoast" in track
assert "CADisplayLink" not in track and "Timer." not in track
pacing = Path("LiveContainer/LCFramePacing.m").read_text()
assert "requiresContinuousUpdates = NO" in pacing and "preferredFrameRateRange" in pacing
assert "CADisplayLink" not in pacing and "requiresContinuousUpdates = YES" in pacing
assert "expireAt:CACurrentMediaTime()" in pacing and "motionAt:CACurrentMediaTime()" in pacing
assert "LCHomeInteractiveMotion" in pacing and "LCHomeInteractiveMotion" in (views / "AppList/LCHomeDrag.swift").read_text()
assert "LCObserveFramePacing();" in Path("LiveContainer/LCBootstrap.m").read_text()
for host in ("LiveContainer", "LiveProcess"):
    assert plistlib.loads(Path(host, "Info.plist").read_bytes())["CADisableMinimumFrameDurationOnPhone"] is True
print("OK: interruptible page animation, native fallback, bounded motion requests and ProMotion keys in both hosts")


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


assert verify(fixture(False)) == "test"
for invalid in [fixture(True), fixture(False, home=False)] + [fixture(False, missing) for missing in ESSENTIAL]:
    try:
        verify(invalid)
    except (KeyError, ValueError):
        continue
    raise AssertionError("Validation accepted an incomplete or non-standalone package")
print("OK: standalone package checker rejects missing and extraneous components")
