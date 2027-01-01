<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <img src="Resources/Mac.xcassets/AppIcon.appiconset/icon-128@2x.png" width="104" height="104" alt="LumaDial TV">
</p>

<h1 align="center">LumaDial TV</h1>

<p align="center">
  <strong>Live TV and Bilibili playback for Apple TV and Mac.</strong><br>
  Open a subscription collection to play. Press arrows to tune, or swipe through stills and click to confirm.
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
  <a href="#bilibili">Bilibili setup</a> ·
  <a href="Docs/Usage.md">Usage</a> ·
  <a href="Docs/Development.md">Development</a> ·
  <a href="Docs/Architecture.md">Architecture</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

## Interface and interaction

- **Clear glass surfaces.** Rounded collection cards, translucent tabs and buttons, with subtle scale and brightness changes for focus. Native Liquid Glass on OS version 26 and later.
- **Open a collection to play.** The Live page shows an icon, subscription name and channel count. Move focus across Live, Bilibili, Favorites and Sources to switch pages.
- **Subscription management.** A centered list with individual enable, disable, refresh and removal actions. The tvOS glass editor preserves the background appearance and opens the system keyboard when an input is selected.
- **Black glass icon.** Layered panes, silver rim reflections and separate foreground and background layers for Apple TV. See [Design/](Design/) for the source artwork.
- **Optional motion background.** Supply your own silent local video, or use the static fallback. Apple system wallpapers are excluded. See the [setup guide](Docs/Development.md#本机动态壁纸).
- **Bilibili.** QR sign-in, live keyword search, video search and multipart playback. The input sits to the left of the Live / Video segmented control. Confirm on the keyboard to search and select a result to watch. See [setup and limitations](Docs/Bilibili.md).

## App in action

<p align="center">
  <a href="Docs/Showcase/home.png"><img src="Docs/Showcase/home.png" width="49%" alt="Current home screen with rounded glass collection cards and centered tabs"></a>
  <a href="Docs/Showcase/sources.png"><img src="Docs/Showcase/sources.png" width="49%" alt="Current subscription screen with a narrower centered glass list"></a>
</p>
<p align="center">
  <a href="Docs/Showcase/bilibili-live.png"><img src="Docs/Showcase/bilibili-live.png" width="49%" alt="Bilibili live keyword search with the account name hidden"></a>
  <a href="Docs/Showcase/bilibili-videos.png"><img src="Docs/Showcase/bilibili-videos.png" width="49%" alt="Compact Bilibili video results with the account name hidden"></a>
</p>

<p align="center"><sub>Screenshots show locally configured subscriptions and a motion background; the open-source version includes neither these subscriptions nor the system wallpaper video.</sub></p>

## Try it

| Platform | Minimum OS | Build from source |
| --- | --- | --- |
| Apple TV | tvOS 17 | Run the `LumaDialTV` scheme on a paired Apple TV or a tvOS simulator |
| Mac | macOS 14 | Run the `LumaDialMac` scheme with My Mac as the destination |

The app starts with an empty library. Choose **添加订阅** (Add subscription), enter an M3U or M3U8 URL you have permission to use, and choose **验证并保存** (Validate and save). Repeat to add separate playback collections. The repository includes no working channel subscriptions or broadcast images.

## Apple TV

Move focus left or right across the tabs to switch pages. Returning from the content area restores focus to the active tab.

| During playback | Siri Remote |
| --- | --- |
| Tune immediately | Press right or up for the next channel, left or down for the previous one |
| Reveal the channel strip | Swipe up to start on the current channel |
| Browse channels | Swipe horizontally, then lift to let the cards settle |
| Confirm | Click the center to play the highlighted channel, even after scrolling stops |
| Dismiss | Swipe down or press Back to keep watching the original channel |

Only the main stream plays while you browse. A card can use a static image from the optional `tvg-snapshot` attribute or a frame captured during the current session. Channels without an image are still selectable by name.

## Mac

Add, disable and refresh subscriptions individually. Drag across the player to browse and click the center card to tune in.

If a player accepts only one subscription, open the share panel on the Mac and enable **开启局域网分享** (Share on the local network). Add the resulting M3U URL on your other device. Keep the Mac app running while clients refresh the playlist. Each device streams directly from the original provider.

**Sharing is off by default.** The playlist is served over HTTP and can contain stream credentials. Use a trusted network, keep the URL private and stop sharing when finished.

## Bilibili

Open the Bilibili tab, choose **扫码登录** (QR sign-in), then scan and confirm with the Bilibili mobile app. Sign in separately on Apple TV and Mac. Credentials stay in each device's Keychain; signing out clears the local credentials.

| Mode | Input and controls |
| --- | --- |
| Live search | Select Live, enter a keyword or streamer name, then confirm on the keyboard. Select a result to open the room; browse pages or return to recommendations and followed rooms |
| Open a room directly | Enter a room number or a full `https://live.bilibili.com/ROOM_ID` link and confirm |
| Video search | Select Video, enter a keyword and confirm. Selecting a card plays its first part immediately; BV IDs and full video links also work |
| Parts and seeking | Swipe to preview parts and click to confirm. Swipe up to reveal the strip and down to dismiss it. With the strip hidden, click to open the progress panel; arrows seek by 10 seconds |

Live playback has no seeking controls. Video playback currently uses compatible MP4 sources supplied by the service; not all quality levels, paid series or content requiring additional authorization are supported. Account sessions, private subscriptions and media URLs are excluded from the repository. Account names are hidden in the screenshots. See the [full setup and limitations](Docs/Bilibili.md).

## More features

- The Live page groups enabled subscriptions into separate collections. Optional local CCTV and provincial presets share one collection when configured; these presets are not included in the repository. Open a collection to play its first channel. Channel navigation follows the filtered list inside the collection.
- Save favorites and keep the last successful channel list when a refresh fails.
- Import multichannel M3U playlists, single HLS streams and relative URLs. The Live menu links to official web pages.
- Earlier systems use compatible fallback materials. The live player omits seeking controls.

## Get started

Use a Mac with full Xcode and the tvOS 26 and macOS 26 SDKs or later. The shared schemes are checked in. The project has been tested with Xcode 27.0.

```sh
git clone https://github.com/popzier/LumaDialTV.git
cd LumaDialTV
open LumaDialTV.xcodeproj
```

### Install on Apple TV

Choose the `LumaDialTV` scheme. For a physical Apple TV, set your own signing team and a unique bundle identifier, select the paired device and press ⌘R. For a simulator, install a tvOS runtime first. The [simulator launcher](打开电视模拟器.command) builds, installs and opens the app.

### Build the Mac app

```sh
bash Scripts/build.sh mac
open .build/Xcode/Build/Products/Release/LumaDialMac.app
```

## Checks and tests

```sh
swift test
bash Scripts/integration.sh
bash Scripts/build.sh sim
bash Scripts/build.sh tv
```

The integration test needs Python 3 and FFmpeg. It serves temporary HLS streams on the loopback interface. The `tv` build is unsigned. Verify clickpad behavior with a physical remote.

## Repository map

| Path | Contents |
| --- | --- |
| [App/](App/) | SwiftUI views, AVKit playback, remote input, thumbnails and local sharing |
| [Core/](Core/) | Playlist parsing, channel navigation, favorites, momentum and export |
| [Resources/](Resources/) | App icons and configuration |
| [Design/](Design/) | Glass mark artwork and generation notes |
| [Scripts/](Scripts/) | Builds, tests and asset generation |
| [Tests/](Tests/) | Core unit tests |
| [Docs/](Docs/) | Usage, development and architecture guides in Chinese, simulator screenshots |

## Contributing

Read the [contribution guide](CONTRIBUTING.md) or open an [issue](https://github.com/popzier/LumaDialTV/issues) with your platform, OS version and reproduction steps. Remove private URLs, device identifiers and credentials from logs and screenshots.

## License

[MIT License](LICENSE)
