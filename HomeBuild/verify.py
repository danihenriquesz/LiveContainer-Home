"""Check the two archived products without installing or running them."""
import plistlib
import struct
import sys
import zipfile

ROOT = "Payload/LiveContainer.app/"
ARM64 = 0x0100000C
ESSENTIAL = (
    "LiveContainer", "Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI",
    "Frameworks/LiveContainerShared.framework/LiveContainerShared",
    "Frameworks/TweakLoader.dylib", "Frameworks/TestJITLess.dylib",
    "PlugIns/LiveProcess.appex/LiveProcess",
    "PlugIns/LaunchAppExtension.appex/LaunchAppExtension",
    "PlugIns/ShareExtension.appex/ShareExtension",
)
SIDESTORE = (
    "Frameworks/SideStoreSupport.framework/SideStoreSupport",
    "Frameworks/SideStoreApp.framework/SideStore",
    "PlugIns/LiveWidgetExtension.appex/LiveWidgetExtension",
)


def arm64(stream):
    header = stream.read(8)
    if len(header) != 8:
        return False
    magic, cpu = struct.unpack("<II", header)
    if magic == 0xFEEDFACF:
        return cpu == ARM64
    magic, count = struct.unpack(">II", header)
    if magic not in (0xCAFEBABE, 0xCAFEBABF) or not 1 <= count <= 64:
        return False
    stride = 20 if magic == 0xCAFEBABE else 32
    return any(stream.read(stride)[:4] == struct.pack(">I", ARM64) for _ in range(count))


def verify(path, with_store):
    with zipfile.ZipFile(path) as ipa:
        files = set(ipa.namelist())
        if len(files) != len(ipa.infolist()) or ipa.testzip() is not None:
            raise ValueError(f"{path} contains duplicate or corrupt files")
        info = plistlib.loads(ipa.read(ROOT + "Info.plist"))
        if info.get("CFBundleExecutable") != "LiveContainer" or not info.get("CFBundleVersion"):
            raise ValueError("Invalid app metadata")
        for entry in ESSENTIAL + (SIDESTORE if with_store else ()):
            with ipa.open(ROOT + entry) as stream:
                if not arm64(stream):
                    raise ValueError(f"Expected an arm64 executable at {entry}")
            if ".appex/" in entry:
                parent, name = entry.rsplit("/", 1)
                meta = plistlib.loads(ipa.read(ROOT + parent + "/Info.plist"))
                if meta.get("CFBundleExecutable") != name:
                    raise ValueError(f"Incorrect extension executable in {parent}")
        if not with_store and any(ROOT + entry in files for entry in SIDESTORE):
            raise ValueError("Unexpected SideStore files in standalone package")
        if with_store:
            schemes = {s for block in info.get("CFBundleURLTypes", []) for s in block.get("CFBundleURLSchemes", [])}
            if "sidestore" not in schemes or ROOT + "Frameworks/SideStoreApp.framework/LCAppInfo.plist" not in files:
                raise ValueError("Incomplete SideStore integration")
        ui = ipa.read(ROOT + "Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI")
        if b"LCHomeWallpaper.jpg" not in ui:
            raise ValueError("Missing compiled Home launcher")
        strings = ipa.read(ROOT + "en.lproj/Localizable.strings")
        if not any("lc.home.title".encode(enc) in strings for enc in ("utf-8", "utf-16-le", "utf-16-be")):
            raise ValueError("Missing Home localization")
        return info["CFBundleVersion"]


def verify_appearance(path):
    with zipfile.ZipFile(path) as ipa:
        info = plistlib.loads(ipa.read(ROOT + "Info.plist"))
        assert info["CFBundleDisplayName"] == "LiveContainer"
        for key in ("CFBundleIcons", "CFBundleIcons~ipad"):
            assert info[key]["CFBundlePrimaryIcon"]["CFBundleIconName"] == "AppIcon"
            assert {"AppIconGrey", "AppIconClassic"} <= set(info[key]["CFBundleAlternateIcons"])
        for icon in ("AppIcon", "AppIconClassic", "AppIconGrey"):
            for size in ("60x60@2x.png", "76x76@2x~ipad.png"):
                assert ipa.read(ROOT + icon + size).startswith(b"\x89PNG")
        ui = ROOT + "Frameworks/LiveContainerSwiftUI.framework/"
        binary = ipa.read(ui + "LiveContainerSwiftUI")
        for marker in (b"LCHomeAppearance.v1", b"shortcuts://create-shortcut", b"setAlternateIconName:completionHandler:"):
            assert marker in binary, marker
        strings = plistlib.loads(ipa.read(ui + "pt-PT.lproj/HomeAppearance.strings"))
        assert strings["edit"] == "Nome e ícone" and strings["save"] == "Guardar"
        print(f"OK: host icons, app editor and Portuguese in {path}")


if __name__ == "__main__":
    standalone = verify(sys.argv[1], False)
    combined = verify(sys.argv[2], True)
    for package in sys.argv[1:3]:
        verify_appearance(package)
    if standalone != combined:
        raise ValueError("IPA versions do not match")
    print(f"Verified both LiveContainer Home packages built from {standalone}")
