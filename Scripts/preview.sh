#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
if [[ ! -s .build/ipadsim ]]; then
    xcrun simctl create 'LumaDial TV · 界面预览' com.apple.CoreSimulator.SimDeviceType.iPad-Air-13-inch-M3 com.apple.CoreSimulator.SimRuntime.iOS-26-0 > .build/ipadsim
fi
device=$(cat .build/ipadsim)
xcrun simctl bootstatus "$device" -b
bundle=.build/LumaDialPreview.app
mkdir -p "$bundle"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.example.lumadial.preview</string>
<key>CFBundleExecutable</key><string>LumaDialPreview</string>
<key>CFBundleName</key><string>LumaDial TV预览</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>17.0</string>
<key>LSRequiresIPhoneOS</key><true/>
<key>UIDeviceFamily</key><array><integer>2</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIRequiresFullScreen</key><true/>
<key>UISupportedInterfaceOrientations</key><array>
<string>UIInterfaceOrientationLandscapeLeft</string><string>UIInterfaceOrientationLandscapeRight</string>
</array>
<key>UIStatusBarHidden</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict>
<key>NSLocalNetworkUsageDescription</key><string>读取你添加的局域网电视源</string>
</dict></plist>
PLIST
xcrun --sdk iphonesimulator swiftc -target arm64-apple-ios17.0-simulator -j 8 Core/*.swift App/*.swift -o "$bundle/LumaDialPreview"
for list in Resources/CCTV.m3u Resources/Satellite.m3u; do
    if [[ -f "$list" ]]; then cp "$list" "$bundle/"; fi
done
if [[ -d Resources/Snapshots ]]; then cp -R Resources/Snapshots "$bundle/"; fi
if [[ -f Resources/DesktopBackdrop.mov ]]; then cp Resources/DesktopBackdrop.mov "$bundle/"; fi
codesign -fs - "$bundle"
xcrun simctl install "$device" "$bundle"
data_dir=$(xcrun simctl get_app_container "$device" org.example.lumadial.preview data)
export SIMCTL_CHILD_PREVIEW_FONT="$data_dir/Documents/preview.ttc"
if [[ -f "/System/Library/Fonts/STHeiti Medium.ttc" ]]; then
    cp "/System/Library/Fonts/STHeiti Medium.ttc" "$SIMCTL_CHILD_PREVIEW_FONT"
else
    unset SIMCTL_CHILD_PREVIEW_FONT
fi
xcrun simctl launch --terminate-running-process "$device" org.example.lumadial.preview
open -b com.apple.dt.Devices
