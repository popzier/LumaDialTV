# 开发指南

[返回项目首页](../README.md) · [架构](Architecture.md)

## 构建

使用 macOS 和完整 Xcode。代码包含系统版本 26 的 SwiftUI API，需要包含这些 API 的 SDK。部署目标为 tvOS 17 和 macOS 14。本项目用 Xcode 27.0 验证。共享工程无需重新生成。

```sh
open LumaDialTV.xcodeproj
bash Scripts/build.sh sim
bash Scripts/build.sh tv
bash Scripts/build.sh mac
```

构建产物位于 `.build/Xcode/Build/Products/`。脚本使用 Release 配置。`sim` 生成模拟器应用，`tv` 做未签名的设备编译，`mac` 使用本地临时签名。

真机运行时，请选择 `LumaDialTV` Scheme，在 Xcode 的 Signing & Capabilities 中设置自己的 Team 与唯一 Bundle ID。选择配对完成的 Apple TV 后按 ⌘R。提交改动前检查工程差异，避免把本地签名配置带入版本库。

## 测试

```sh
swift test
bash Scripts/integration.sh
```

Swift 包测试覆盖列表解析、来源管理、收藏、合并导出和选台手势。集成测试需要 Python 3 及支持 H.264 和 AAC 的 FFmpeg，在本机回环接口生成和提供测试用 HLS 数据，验证实际解码、换台、失败恢复、静态预览与分享。测试使用独立的临时存储。

手动验收时，请依次验证左右切页、返回频道区、按键换台、上滑、横滑后停留、按中间键确认、下滑和播放／暂停。模拟器的方向键可以验证按键行为，间接触控手感需要实体遥控器。

如果要检查自己的频道，可在项目根目录运行 `bash Scripts/check-live.sh /path/to/private.m3u`。文件应使用完整的频道地址。脚本会连接源站并尝试并发播放，不属于默认测试。请勿将列表或输出日志提交到仓库。

## 资源与工具

`Scripts/Icons.swift` 生成两个平台的图标。原图位于 `Design/GlassMark.png`，图标重建不需要再次调用图像生成服务。只有需要重建工程时才需要 Ruby 和 `xcodeproj`，运行 `ruby Scripts/Project.rb` 会重写工程文件。它可以识别本机可选的 `Resources/CCTV.m3u`、`Resources/Satellite.m3u` 及 `Resources/Snapshots/`。个人资源已列入忽略规则。打包前检查工程引用与最终应用内容。

iPad 预览脚本仅用于检查触摸和布局，预设需要 iOS 26 模拟器。正式目标为 tvOS 和 macOS。


## 本机动态壁纸

可将有权使用的无音轨视频保存为本机的 `Resources/DesktopBackdrop.mov`，再重新生成工程。此步骤需要 Ruby 的 `xcodeproj` 包。

```sh
# 将你自己的无音轨视频复制到 Resources/DesktopBackdrop.mov 后执行
ruby Scripts/Project.rb
bash Scripts/build.sh sim
```

首页会循环播放，退到后台或启用减少动态效果后暂停。没有此文件时使用纯灰背景。仓库忽略该文件，不包含 Apple 的系统壁纸。
