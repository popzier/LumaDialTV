<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="Resources/Mac.xcassets/AppIcon.appiconset/icon-128@2x.png" width="104" height="104" alt="LumaDial TV">
</p>

<h1 align="center">LumaDial TV</h1>

<p align="center">
  <strong>Apple TV 与 Mac 上的多源直播与 B 站播放器。</strong><br>
  按订阅分组，打开即播。方向键直接换台，滑动浏览截图，中间键确认。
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
  <a href="#哔哩哔哩">B 站设置</a> ·
  <a href="Docs/Usage.md">使用指南</a> ·
  <a href="Docs/Development.md">开发指南</a> ·
  <a href="Docs/Architecture.md">项目架构</a> ·
  <a href="CONTRIBUTING.md">参与贡献</a>
</p>

## 界面与交互

- **通透玻璃**　大圆角卡片、透明 Tab 和按钮，焦点用轻微放大与提亮提示。系统版本 26 及以上使用原生 Liquid Glass。
- **分组即播**　首页只显示图标、订阅名称和频道数，点开直接播放该组频道。顶部保留「直播」「哔哩哔哩」「收藏」「订阅源」，左右移动焦点即可切页。
- **轻量订阅管理**　列表居中显示，可分别启用、停用、刷新或移除订阅。tvOS 添加订阅使用玻璃弹窗，背景保留透明效果，遥控器按下输入框即可打开系统键盘。
- **黑色玻璃图标**　叠层标识、银色边缘高光，以及适用于 Apple TV 的前景和背景图层。设计素材见 [Design/](Design/)。
- **可选动态背景**　支持导入本机无音轨视频。未配置时使用静态背景；仓库不包含 Apple 系统壁纸。[配置方法](Docs/Development.md#本机动态壁纸)
- **哔哩哔哩**　扫码登录、直播关键词搜索、视频搜索与分 P 点播。输入框位于「直播 / 视频」分段控件左侧，键盘确认后直接搜索，点击结果即可观看。[使用说明与接口限制](Docs/Bilibili.md)

## 实际运行效果

<p align="center">
  <a href="Docs/Showcase/home.png"><img src="Docs/Showcase/home.png" width="49%" alt="新版主页：大圆角玻璃分组卡片与居中标签栏"></a>
  <a href="Docs/Showcase/sources.png"><img src="Docs/Showcase/sources.png" width="49%" alt="新版订阅管理：收窄居中的透明列表"></a>
</p>
<p align="center">
  <a href="Docs/Showcase/bilibili-live.png"><img src="Docs/Showcase/bilibili-live.png" width="49%" alt="B 站直播关键词搜索，账号名称已隐藏"></a>
  <a href="Docs/Showcase/bilibili-videos.png"><img src="Docs/Showcase/bilibili-videos.png" width="49%" alt="B 站紧凑视频搜索结果，账号名称已隐藏"></a>
</p>

<p align="center"><sub>截图展示本机已配置的订阅和动态背景；开源版本不附带这些订阅与系统壁纸视频。</sub></p>

## 下载与测试

| 平台 | 系统要求 | 如何体验 |
| --- | --- | --- |
| Apple TV | tvOS 17+ | 用 Xcode 选择 `LumaDialTV`，运行在配对的 Apple TV 或 tvOS 模拟器上 |
| Mac | macOS 14+ | 用 Xcode 选择 `LumaDialMac`，在「My Mac」上运行 |

当前提供源码。应用不附带直播源、频道凭证或节目截图。首次打开时，选择「添加订阅」，填写你有权使用的 M3U 或 M3U8 地址，点「验证并保存」。重复添加后，首页按订阅显示独立播放入口。也可以进入「哔哩哔哩」，使用直播、视频搜索和兼容线路点播。

## Apple TV

顶部焦点移到哪个标签，就打开哪个页面。从内容区向上返回时，焦点回到当前标签。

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

## 哔哩哔哩

进入顶部「哔哩哔哩」，选择「扫码登录」，用 B 站手机客户端扫码并确认。Apple TV 和 Mac 分别登录；凭证保存在各自的本机钥匙串。选择「退出登录」可清除本机凭证。

| 模式 | 输入与操作 |
| --- | --- |
| 直播搜索 | 切到「直播」，输入直播关键词或主播名，按键盘「搜索」展示结果，点击卡片进入直播间；可翻页或返回推荐、关注列表 |
| 直接进入直播间 | 输入房间号或完整的 `https://live.bilibili.com/房间号` 链接，键盘确认后直接进入 |
| 视频搜索 | 切到「视频」，输入关键词后按键盘「搜索」，点击卡片直接播放首个分 P；也可输入 BV 号或完整视频链接 |
| 分 P 与进度 | 左右滑动浏览分 P，中间键确认；上滑展开、下滑收起卡片条。卡片条收起后，中间键打开进度面板，左右按键调整 10 秒 |

直播不显示快进、快退操作。点播目前使用服务端提供的兼容 MP4 线路，暂不支持全部清晰度、付费番剧或需要额外授权的内容。登录态、私人订阅和媒体地址均不随仓库分发；本页截图已隐藏账号名称。完整步骤见 [B 站设置与限制](Docs/Bilibili.md)。

## 更多功能

- 「直播」按已启用的订阅显示入口。若本机配置了可选的央视、卫视预设，它们合并为「央视与卫视」一组；开源版本默认不提供这些预设。点开直接播放组内第一个频道，换台遍历该组的筛选结果。
- 收藏常看的频道。单个订阅刷新失败时，保留上一次成功的频道列表。
- 识别多频道 M3U、单频道 HLS 和相对路径。「直播」菜单提供官方网页入口。
- 直播页隐藏进度条和快进、快退操作。较早系统提供兼容材质界面。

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
| [Design/](Design/) | 玻璃标识原图与生成说明 |
| [Scripts/](Scripts/) | 构建、测试和资源生成工具 |
| [Tests/](Tests/) | 核心逻辑的单元测试 |
| [Docs/](Docs/) | 使用指南、架构、开发说明和模拟器截图 |

## 参与贡献

欢迎阅读[贡献指南](CONTRIBUTING.md)，或在 [Issues](https://github.com/popzier/LumaDialTV/issues) 反馈设备型号、系统版本和复现步骤。上传截图和日志前请移除私人链接、设备标识与访问凭证。

## 许可证

[MIT License](LICENSE)
