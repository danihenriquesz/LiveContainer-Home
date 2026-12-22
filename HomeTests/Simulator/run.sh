#!/usr/bin/env bash
# Build the isolated launcher with the same Swift files as the device target.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
output="$PWD/SimulatorChecks"
mkdir -p "$output"
src=LiveContainerSwiftUI/Views/AppList
cp "$src"/LCHome{Layout,View,Wallpaper,FolderView,Drag}.swift "$src"/LCAppBanner/LCHomeIcon.swift HomeTests/Simulator/*.swift "$work"
(
  cd "$work"
  xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 5 \
      -target "$(uname -m)-apple-ios16.0-simulator" Launcher.swift LCHome*.swift
)
echo "Checked launcher against the simulator SDK"
if ! ruby -rxcodeproj -e 'exit' >/dev/null 2>&1; then
    gem install xcodeproj -v 1.27.0 --no-document --user-install
fi
phone=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
data=json.load(sys.stdin)["devices"]
available=[(platform,device) for platform,devices in data.items() if "iOS-" in platform for device in devices if "iPhone" in device["name"]]
assert available, "No available iPhone simulator"
print(max(available,key=lambda pair: (int(pair[0].split("iOS-")[1].split("-")[0]), "Pro Max" in pair[1]["name"], pair[1]["name"]))[1]["udid"])')
echo "Testing the launcher on $phone"
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO
xcrun simctl boot "$phone" || true
cd "$work"
ruby -rxcodeproj <<'RUBY'
project = Xcodeproj::Project.new('Smoke.xcodeproj')
app = project.new_target(:application, 'Launcher', :ios, '16.0')
tests = project.new_target(:ui_test_bundle, 'LauncherTests', :ios, '16.0')
tests.add_dependency(app)
[app, tests].each do |target|
  target.build_configurations.each do |config|
    config.build_settings.merge!({
      'PRODUCT_BUNDLE_IDENTIFIER' => "org.example.HomeCheck.#{target.name}",
      'SWIFT_VERSION' => '5.0',
      'GENERATE_INFOPLIST_FILE' => 'YES',
      'TARGETED_DEVICE_FAMILY' => '1',
      'IPHONEOS_DEPLOYMENT_TARGET' => '16.0',
      'CODE_SIGN_STYLE' => 'Automatic'
    })
    if target == tests
      config.build_settings['TEST_TARGET_NAME'] = 'Launcher'
    else
      config.build_settings['INFOPLIST_KEY_UILaunchScreen_Generation'] = 'YES'
      config.build_settings['INFOPLIST_KEY_UIApplicationSceneManifest_Generation'] = 'YES'
    end
  end
end
Dir['*.swift'].sort.each do |path|
  target = path == 'LauncherTests.swift' ? tests : app
  target.source_build_phase.add_file_reference(project.main_group.new_file(path))
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, tests)
scheme.save_as(project.path, 'Launcher', true)
RUBY
result=0
xcodebuild test -scheme Launcher -project Smoke.xcodeproj -destination "id=$phone" \
    -parallel-testing-enabled NO -resultBundlePath Result.xcresult -derivedDataPath Products \
    COMPILER_INDEX_STORE_ENABLE=NO > smoke.log 2>&1 || result=$?
grep -Ei 'error:|test case |test suite |testing failed|executed [0-9]|TEST (FAILED|SUCCEEDED)' smoke.log | cut -c1-400 | tail -65 || true
if [[ -d Result.xcresult ]]; then
    xcrun xcresulttool export attachments --path Result.xcresult --output-path "$output" >/dev/null || true
fi
exit "$result"
