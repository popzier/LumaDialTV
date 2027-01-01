<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="Resources/Mac.xcassets/AppIcon.appiconset/icon-128@2x.png" width="104" height="104" alt="LumaDial TV">
</p>

<h1 align="center">LumaDial TV</h1>

<p align="center">
  <strong>在 Apple TV 和 Mac 上，把多个直播订阅放进同一张频道表。</strong><br>
  按方向键直接换台。想先看看其他频道，滑动遥控器浏览截图，按中间键确认。
</p>

<p align="center">
  <a href="#apple-tv"><img src="https://img.shields.io/badge/tvOS-17%2B-202735?logo=apple" alt="tvOS 17+"></a>
  <a href="#mac"><img src="https://img.shields.io/badge/macOS-14%2B-202735?logo=apple" alt="macOS 14+"></a>
  <a href="App/Player.swift"><img src="https://img.shields.io/badge/SwiftUI-AVKit-E7623C?logo=swift&amp;logoColor=white" alt="SwiftUI · AVKit"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-19806C" alt="MIT License"></a>
</p>

<p align="center">
  <a href="#apple-tv">Apple TV</a> ·
  <a href="#mac">Mac</a> ·
  <a href="Docs/Usage.md">使用指南</a> ·
  <a href="Docs/Development.md">开发指南</a> ·
  <a href="Docs/Architecture.md">项目架构</a> ·
  <a href="CONTRIBUTING.md">参与贡献</a>
</p>

<p align="center">
  <img src="Docs/Showcase/LumaDialTV.gif" width="720" alt="从频道表进入播放，滑动浏览截图并确认换台">
</p>

<p align="center">
  <a href="Docs/Showcase/LumaDialTV.mp4">查看高清 MP4 · 12 秒</a><br>
  <sub>录制于 tvOS 模拟器。演示使用脚本模拟遥控器输入，画面来自本机生成的测试频道。</sub>
</p>

<details>
<summary>查看四张高清截图</summary>

<p align="center">
  <a href="Docs/Showcase/welcome.png"><img src="Docs/Showcase/welcome.png" width="23%" alt="添加订阅"></a>
  <a href="Docs/Showcase/channels.png"><img src="Docs/Showcase/channels.png" width="23%" alt="频道列表"></a>
  <a href="Docs/Showcase/strip.png"><img src="Docs/Showcase/strip.png" width="23%" alt="滑动选台"></a>
  <a href="Docs/Showcase/live.png"><img src="Docs/Showcase/live.png" width="23%" alt="全屏播放"></a>
</p>

</details>

## 下载与测试

| 平台 | 系统要求 | 如何体验 |
| --- | --- | --- |
| Apple TV | tvOS 17+ | 用 Xcode 选择 `LumaDialTV`，运行在配对的 Apple TV 或 tvOS 模拟器上 |
| Mac | macOS 14+ | 用 Xcode 选择 `LumaDialMac`，在「My Mac」上运行 |

当前提供源码。应用不附带直播源、频道凭证或节目截图。首次打开时，选择「添加订阅」，填写你有权使用的 M3U 或 M3U8 地址，点「验证并保存」。重复添加即可合并显示多个订阅。

## Apple TV

顶部焦点移到哪个标签，就打开哪个页面。从频道区向上返回时，焦点回到当前标签。

| 全屏播放时 | 遥控器操作 |
| --- | --- |
| 切到下一台或上一台 | 按右键或上键切到下一台，按左键或下键切到上一台 |
| 展开频道条 | 向上滑动，先显示当前频道 |
| 浏览多台 | 左右滑动，卡片跟着手指移动，松手后减速对齐 |
| 确认换台 | 按中间键切到白框中的频道。卡片停稳后仍可确认 |
| 收起频道条 | 向下滑动或按返回键，继续播放原频道 |

浏览时只有主画面在播放。频道卡片可显示订阅中 `tvg-snapshot` 指定的静态图，或本次观看时取得的一帧。没有图片的频道仍可按名称选择。详见[列表格式与遥控器说明](Docs/Usage.md)。

## Mac

在 Mac 上可以添加、停用和刷新各个订阅，拖动浏览频道，点按中间卡片换台。

如果另一台播放器只接受一个订阅，点击 Mac 右上角的分享图标，选择「开启局域网分享」，将生成的 M3U 链接添加到对方设备。Mac 负责提供列表，各台设备直接连接直播源。更新列表时请保持 Mac 端运行。

**分享默认关闭。** 分享地址使用 HTTP，持有链接的局域网设备可以读取频道地址和其中的凭证。请在可信网络中使用，结束后停止分享。

## 更多功能

- 「直播」首页按央视、卫视和其他频道分组，显示各组数量。可以按名称、订阅或分组筛选，换台顺序与当前页面一致。
- 收藏常看的频道。单个订阅刷新失败时，保留上一次成功的频道列表。
- 识别多频道 M3U、单频道 HLS 和相对路径。「央视」页可以按名称与分组筛选，也提供官方网页入口。
- 系统版本 26 及以上使用原生 Liquid Glass，较早系统提供兼容界面。直播页隐藏进度条和快进、快退操作。

## 开始开发

在 Mac 上安装完整 Xcode，使用带有 tvOS 26 和 macOS 26 或更新 SDK 的版本。工程已经包含共享 Scheme，常规构建无需重新生成。项目在 Xcode 27.0 上验证过。

```sh
git clone https://github.com/popzier/LumaDialTV.git
cd LumaDialTV
open LumaDialTV.xcodeproj
```

### 安装到 Apple TV

在 Xcode 中选择 `LumaDialTV`，为真机设置自己的签名团队和唯一的 Bundle ID，选择已配对的 Apple TV 后按 ⌘R。也可以先在已安装 tvOS 运行环境的 Mac 上双击 [打开电视模拟器.command](打开电视模拟器.command)。

### 从源码构建 Mac 版

```sh
bash Scripts/build.sh mac
open .build/Xcode/Build/Products/Release/LumaDialMac.app
```

## 检查与测试

```sh
swift test
bash Scripts/integration.sh
bash Scripts/build.sh sim
bash Scripts/build.sh tv
```

集成测试使用 Python 3 和 FFmpeg 在本机提供临时 HLS 频道。`tv` 只检查未签名的设备构建。真实遥控器的触控手感需要在 Apple TV 上验证。详见[开发指南](Docs/Development.md)。

## 仓库导航

| 路径 | 内容 |
| --- | --- |
| [App/](App/) | SwiftUI 页面、AVKit 播放、遥控器输入、截图与局域网分享 |
| [Core/](Core/) | 订阅解析、频道顺序、收藏、惯性滚动和列表导出 |
| [Resources/](Resources/) | 应用图标和运行配置 |
| [Scripts/](Scripts/) | 构建、测试和资源生成工具 |
| [Tests/](Tests/) | 核心逻辑的单元测试 |
| [Docs/](Docs/) | 使用指南、架构、开发说明和演示 |

## 参与贡献

欢迎阅读[贡献指南](CONTRIBUTING.md)，或在 [Issues](https://github.com/popzier/LumaDialTV/issues) 反馈设备型号、系统版本和复现步骤。上传截图和日志前请移除私人链接、设备标识与访问凭证。

## 许可证

[MIT License](LICENSE)
