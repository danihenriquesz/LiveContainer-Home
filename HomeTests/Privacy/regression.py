"""Compare the source contracts of Home 1.1.2 and the current checkout.

This suite checks the real entry points, not iOS behavior. Security.framework
and runtime injection require the separate signed-device exercise.
"""
import argparse
from pathlib import Path
import re
import subprocess

REFERENCE = "b720869ae9c8f41422ce717b08591fcce0399e93"
root = Path(__file__).resolve().parents[2]


def source(path, ref):
    if ref:
        return subprocess.check_output(["git", "show", f"{ref}:{path}"], cwd=root).decode()
    return (root / path).read_text()


def section(text, start, end):
    return text.split(start, 1)[1].split(end, 1)[0]


def check(ref=None):
    read = lambda path: source(path, ref)
    sec = read("LiveContainer/Tweaks/SecItem.m")
    boot = read("LiveContainer/LCBootstrap.m")
    model = read("LiveContainerSwiftUI/Models/LCAppModel.swift")
    ui = read("LiveContainerSwiftUI/Views/AppList/AppSettings/LCAppSettingsView.swift")
    ext = section(boot, "NSString *LCRunGuestExtension(", "appMain(argc, argv, envp)")
    main = section(boot, "static NSString* invokeAppMain(", "appExecutableHandle = appHandle;")
    originals = ["SecItemAdd", "SecItemCopyMatching", "SecItemUpdate", "SecItemDelete",
                 "SecKeyCreateRandomKey", "SecKeyCreateWithData", "SecKeyGeneratePair"]
    calls = [len(re.findall(r"\borig_" + name + r"\s*\(", sec)) for name in originals]
    legacy = [
        all(n == 2 for n in calls) and "errSecParam" in sec,
        "keychainGroupId: Int.random" in model and "keychainGroupSet.randomElement()" in ui,
        "SecItemGuestHooksInit();" in main and "SecItemGuestHooksInit();" not in ext,
    ]
    fixed = [
        all(n == 1 for n in calls) and not re.search(
            r"orig_Sec\w+\(\s*(?:query|attributes|parameters|keyData, parameters)\s*[,)]", sec),
        "keychainGroupId: Int.random" not in model and "keychainGroupSet" not in ui
        and "LCPrivacyPrepare" in main,
        all("LCPrivacyStart(" in path and path.index("LCPrivacyStart(") < path.index("dlopen_nolock(")
            for path in (ext, main)),
    ]
    print(f"Source contracts [{ref or 'checkout'}]")
    for name, old, new in zip(("unscoped retries", "per-app allocation", "different extension bootstrap"),
                              legacy, fixed):
        print(f"  {name}: {'PRESENT' if old else 'corrected' if new else 'unrecognized'}")
    if ref:
        if not all(legacy) or any(fixed):
            raise AssertionError("This is not the expected Home 1.1.2 baseline")
    elif not all(fixed) or any(legacy):
        raise AssertionError("A regression was found or a call site needs review")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--baseline", nargs="?", const=REFERENCE, help="check the original source at a Git ref")
    args = parser.parse_args()
    check(args.baseline)
