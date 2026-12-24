"""Check the standalone package without installing or running it."""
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


def verify(path):
    with zipfile.ZipFile(path) as ipa:
        files = set(ipa.namelist())
        if len(files) != len(ipa.infolist()) or ipa.testzip() is not None:
            raise ValueError(f"{path} contains duplicate or corrupt files")
        info = plistlib.loads(ipa.read(ROOT + "Info.plist"))
        if info.get("CFBundleExecutable") != "LiveContainer" or not info.get("CFBundleVersion"):
            raise ValueError("Invalid app metadata")
        for entry in ESSENTIAL:
            with ipa.open(ROOT + entry) as stream:
                if not arm64(stream):
                    raise ValueError(f"Expected an arm64 executable at {entry}")
            if ".appex/" in entry:
                parent, name = entry.rsplit("/", 1)
                meta = plistlib.loads(ipa.read(ROOT + parent + "/Info.plist"))
                if meta.get("CFBundleExecutable") != name:
                    raise ValueError(f"Incorrect extension executable in {parent}")
        if any(name.startswith(ROOT + prefix) for name in files for prefix in
               ("Frameworks/SideStore", "PlugIns/LiveWidgetExtension.appex/")):
            raise ValueError("Unexpected bundled store component")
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
        for target in ("", "PlugIns/LiveProcess.appex/"):
            metadata = plistlib.loads(ipa.read(ROOT + target + "Info.plist"))
            assert metadata.get("CADisableMinimumFrameDurationOnPhone") is True
        shared = ipa.read(ROOT + "Frameworks/LiveContainerShared.framework/LiveContainerShared")
        for marker in (b"LCFramePacing", b"LCHomeInteractiveMotion", b"setRequiresContinuousUpdates:",
                       b"updateLinkForView:actionHandler:",
                       b"updateLinkForWindowScene:actionHandler:", b"setPreferredFrameRateRange:"):
            assert marker in shared, marker
        print("OK: ProMotion configuration in both hosts and window observer in shared runtime")
        shader = ipa.read(ui + "default.metallib")
        assert shader.startswith(b"MTLB") and b"lcHomeLens" in shader
        print("OK: compiled Home refraction shader in the launcher framework")
        binary = ipa.read(ui + "LiveContainerSwiftUI")
        # A 15-byte Swift string (the animation key) can be packed into
        # immediate operands in optimized builds. Check the controller,
        # animated property and rate selector in the UI binary itself.
        for marker in (b"LCHomeTrackController", b"transform.translation.x",
                       b"setPreferredFrameRateRange:", b"LCHomeInteractiveMotion",
                       b"LCHomeLauncherStyle", b"LCHomeAppearance.v1", b"shortcuts://create-shortcut", b"setAlternateIconName:completionHandler:"):
            assert marker in binary, marker
        strings = plistlib.loads(ipa.read(ui + "pt-PT.lproj/HomeAppearance.strings"))
        assert strings["edit"] == "Nome e ícone" and strings["save"] == "Guardar"
        assert strings["launcher"] == "Estilo do ecrã principal"
        print(f"OK: launcher styles, host icons, app editor and Portuguese in {path}")


if __name__ == "__main__":
    build = verify(sys.argv[1])
    verify_appearance(sys.argv[1])
    print(f"Verified standalone LiveContainer Home package built from {build}")
