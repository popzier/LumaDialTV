# 项目架构

[返回项目首页](../README.md) · [开发指南](Development.md)

## 从订阅到播放

| 阶段 | 代码 | 职责 |
| --- | --- | --- |
| 解析 | [Playlist.swift](../Core/Playlist.swift) | 解析 M3U 元数据、相对链接和不同编码，识别单频道 HLS |
| 组织 | [Library.swift](../Core/Library.swift) | 维护订阅、缓存快照、收藏、合并列表和当前频道顺序 |
| 存储 | [Storage.swift](../App/Storage.swift) | 在 tvOS 上用钥匙串保存设置，在 Mac 上使用 Application Support。频道快照写入缓存目录 |
| 协调 | [Store.swift](../App/Store.swift) | 验证订阅、并发刷新、保留失败前的有效快照 |
| 浏览 | [Browser.swift](../App/Browser.swift) | 根据标签、来源、分组和搜索词计算结果，进入播放时固定这一组频道 |
| 播放 | [Player.swift](../App/Player.swift) | 管理 AVPlayer、遥控器事件、播放状态和频道条 |
| 预览 | [ChannelStill.swift](../App/ChannelStill.swift) | 按需加载静态截图，播放后从当前解码画面取一帧 |
| 分享 | [Share.swift](../App/Share.swift) | 在 Mac 上按需提供只读 M3U 列表，随启用的订阅更新 |

## 焦点和换台

首页的 `GlassTabs` 分别记录当前页面和遥控器焦点。焦点在标签之间移动时更新页面，从内容区返回标签栏时回到原标签。

播放页的 `ChannelLineup` 记录正在播放的频道。`ChannelSlide` 独立记录手指位移和惯性滚动位置。横向滚动期间只更新预览。按中间键时才把白框对应的位置转换成目标频道。方向键使用正在播放的频道作为起点，返回和下滑不会改变它。

tvOS 的订阅编辑器在同一个视图层级中显示，背景内容暂时停用，通过独立遮罩压暗，避免系统 Sheet 让底层玻璃材质泛白。输入框使用自定义玻璃焦点面，按下后由 `TVKeyboardField` 打开系统键盘。

## 数据边界

本机存储可能包含订阅地址、访问参数及随机生成的局域网分享路径。播放、台标和截图请求直接发往提供这些资源的服务器。Mac 开启分享后，局域网内持有链接的设备可以读取启用的频道及相关链接。应用不会转发视频内容。
