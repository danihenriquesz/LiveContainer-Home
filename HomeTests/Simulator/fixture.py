"""Create a temporary, dependency-free iOS UI test project outside the app."""
from pathlib import Path
import plistlib

project = Path("Smoke.xcodeproj")
schemes = project / "xcshareddata/xcschemes"
schemes.mkdir(parents=True)
objects = {}


def add(isa, **fields):
    key = f"{len(objects)+1:024X}"
    objects[key] = dict(isa=isa, **fields)
    return key


def configs(**settings):
    debug = add("XCBuildConfiguration", name="Debug", buildSettings=settings)
    return add("XCConfigurationList", buildConfigurations=[debug],
               defaultConfigurationIsVisible="0", defaultConfigurationName="Debug")


sources = []
products = []
root = add("PBXGroup", sourceTree="<group>", children=sources)
product_group = add("PBXGroup", name="Products", sourceTree="<group>", children=products)
sources.append(product_group)
common = configs(SDKROOT="iphoneos", IPHONEOS_DEPLOYMENT_TARGET="16.0",
                 SWIFT_VERSION="5.0", SWIFT_OPTIMIZATION_LEVEL="-Onone",
                 TARGETED_DEVICE_FAMILY="1", CLANG_ENABLE_MODULES="YES",
                 ONLY_ACTIVE_ARCH="YES", GENERATE_INFOPLIST_FILE="YES")
targets = []
attributes = {}
project_id = add("PBXProject", mainGroup=root, productRefGroup=product_group,
                 buildConfigurationList=common, targets=targets,
                 developmentRegion="en", knownRegions=["en", "Base"],
                 attributes=dict(TargetAttributes=attributes, LastUpgradeCheck="2630"),
                 compatibilityVersion="Xcode 14.0", projectDirPath="", projectRoot="")
refs = []
for name, kind, ext, product in [
    ("Launcher", "wrapper.application", ".app", "application"),
    ("LauncherTests", "wrapper.cfbundle", ".xctest", "bundle.ui-testing"),
]:
    is_test = name == "LauncherTests"
    files = []
    for path in sorted(Path(".").glob("*.swift")):
        if (path.stem == "LauncherTests") != is_test:
            continue
        ref = add("PBXFileReference", path=path.name, lastKnownFileType="sourcecode.swift", sourceTree="<group>")
        sources.append(ref)
        files.append(add("PBXBuildFile", fileRef=ref))
    resources = []
    if not is_test:
        for path, file_type in [("LCHomeLens.metal", "sourcecode.metal"), ("LCFramePacing.m", "sourcecode.c.objc")]:
            ref = add("PBXFileReference", path=path, lastKnownFileType=file_type, sourceTree="<group>")
            sources.append(ref)
            files.append(add("PBXBuildFile", fileRef=ref))
        for path, file_type in [("Assets.xcassets", "folder.assetcatalog"), ("HomeAppearance.xcstrings", "text.json.xcstrings"),
                                ("AppIconClassic60x60@2x.png", "image.png"), ("AppIconGrey60x60@2x.png", "image.png")]:
            ref = add("PBXFileReference", path=path, lastKnownFileType=file_type, sourceTree="<group>")
            sources.append(ref)
            resources.append(add("PBXBuildFile", fileRef=ref))
    phases = [add("PBX" + phase + "BuildPhase", buildActionMask="2147483647",
                  files=files if phase == "Sources" else resources if phase == "Resources" else [], runOnlyForDeploymentPostprocessing="0")
              for phase in ("Sources", "Frameworks", "Resources")]
    output = add("PBXFileReference", path=name + ext, explicitFileType=kind, sourceTree="BUILT_PRODUCTS_DIR")
    products.append(output)
    dependencies = []
    settings = dict(PRODUCT_BUNDLE_IDENTIFIER="org.example.HomeCheck." + name, PRODUCT_NAME=name)
    if is_test:
        settings["TEST_TARGET_NAME"] = "Launcher"
        proxy = add("PBXContainerItemProxy", containerPortal=project_id, proxyType="1",
                    remoteGlobalIDString=targets[0], remoteInfo="Launcher")
        dependencies.append(add("PBXTargetDependency", target=targets[0], targetProxy=proxy))
    else:
        settings.update(CLANG_ENABLE_OBJC_ARC="YES", SWIFT_OBJC_BRIDGING_HEADER="LCFramePacing.h",
                        INFOPLIST_KEY_CADisableMinimumFrameDurationOnPhone="YES",
                        ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon",
                        ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES="AppIconClassic AppIconGrey",
                        INFOPLIST_KEY_UILaunchScreen_Generation="YES",
                        INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES")
    target = add("PBXNativeTarget", name=name, productName=name, buildPhases=phases,
                 buildConfigurationList=configs(**settings), productReference=output,
                 dependencies=dependencies, buildRules=[], productType="com.apple.product-type." + product)
    targets.append(target)
    if is_test:
        attributes[target] = dict(TestTargetID=targets[0])
    refs.append(f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" '
                f'BuildableName="{name}{ext}" BlueprintName="{name}" ReferencedContainer="container:Smoke.xcodeproj"/>')

project.joinpath("project.pbxproj").write_bytes(plistlib.dumps(
    dict(archiveVersion="1", classes={}, objectVersion="56", objects=objects, rootObject=project_id)))
schemes.joinpath("Launcher.xcscheme").write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme version="1.7" LastUpgradeVersion="2630">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
  <BuildActionEntries>
   <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{refs[0]}</BuildActionEntry>
   <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{refs[1]}</BuildActionEntry>
  </BuildActionEntries>
 </BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
  <Testables><TestableReference skipped="NO" parallelizable="NO">{refs[1]}</TestableReference></Testables>
  <MacroExpansion>{refs[0]}</MacroExpansion>
 </TestAction>
 <LaunchAction buildConfiguration="Debug">
  <BuildableProductRunnable runnableDebuggingMode="0">{refs[0]}</BuildableProductRunnable>
 </LaunchAction>
</Scheme>
""")
