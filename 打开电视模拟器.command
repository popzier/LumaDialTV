#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
find_runtime() {
    xcrun simctl list -j runtimes | python3 -c '
import json,sys
versions = [r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and r["name"].startswith("tvOS ") and int(r["version"].split(".")[0]) >= 17]
print(max(versions,key=lambda r:tuple(map(int,r["version"].split("."))))["identifier"] if versions else "")'
}
runtime=$(find_runtime)
if [[ -z "$runtime" ]]; then
    if pgrep -f '/xcodebuild -downloadPlatform tvOS' >/dev/null; then
        echo "正在等待 Xcode 完成 tvOS 下载。按 Control-C 可退出等待。"
        while pgrep -f '/xcodebuild -downloadPlatform tvOS' >/dev/null; do
            if [[ -f .build/tvos-download.log ]]; then tail -c 360 .build/tvos-download.log | tr '\r' '\n' | tail -n 1; echo; fi
            sleep 20
        done
    fi
    runtime=$(find_runtime)
    if [[ -z "$runtime" ]]; then
        echo "缺少 tvOS 模拟器运行环境。请在 Xcode 的 Components 中下载 tvOS 后重试。"
        exit 1
    fi
fi
device=$(xcrun simctl list -j devices available | python3 -c '
import json,sys
print(next((d["udid"] for d in json.load(sys.stdin)["devices"].get(sys.argv[1],[]) if d["name"]=="LumaDial TV"), ""))' "$runtime")
if [[ -z "$device" ]]; then
    device=$(xcrun simctl create "LumaDial TV" com.apple.CoreSimulator.SimDeviceType.Apple-TV-4K-3rd-generation-1080p "$runtime")
fi
echo "$device" > .build/tvsim
bundle=".build/Xcode/Build/Products/Release-appletvsimulator/LumaDialTV.app"
if [[ ! -d "$bundle" ]] || [[ -n "$(find App Core Resources -type f -newer "$bundle/LumaDialTV" -print -quit)" ]]; then
    Scripts/build.sh sim
fi
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$bundle"
xcrun simctl launch --terminate-running-process "$device" org.example.lumadial.tv
open -b com.apple.dt.Devices || open -a Simulator
echo "LumaDial TV 已启动。如果设备列表未自动切换，请点选「LumaDial TV」。"
