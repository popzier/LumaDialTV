import SwiftUI
import AVKit
import OSLog

private let biliVODLog = Logger(subsystem: "LumaDialTV.playback", category: "bilibili-vod")

private struct BiliVideoSelection: Identifiable { let id: String }

struct BiliVideoBrowser: View {
    let api: BiliAPI
    @Binding var showingVideos: Bool
    @State private var query = ""
    @State private var request: SearchRequest?
    @State private var results: [BiliVideo] = []
    @State private var pages = 0
    @State private var total = 0
    @State private var loading = false
    @State private var error: String?
    @State private var selection: BiliVideoSelection?
    private struct SearchRequest: Hashable {
        let keyword: String
        var page = 1
        let nonce = UUID()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: u(18)) {
            HStack(spacing: u(30)) {
                #if os(tvOS)
                TVGlassEntry(title: "搜索视频", placeholder: "搜索视频或输入 BV 号 / 视频链接", text: $query, initiallyFocused: true, onSubmit: submit)
                #else
                TextField("搜索视频或输入 BV 号 / 视频链接", text: $query).textFieldStyle(.roundedBorder)
                    .onSubmit { submit() }
                #endif
                BiliContentModePicker(showingVideos: $showingVideos)
            }
            #if os(tvOS)
            .focusSection()
            #endif
            if loading {
                HStack(spacing: u(12)) {
                    ProgressView().tint(.white)
                    Text("正在搜索…").font(.ui(size: u(17)))
                }
            } else if let error {
                HStack(spacing: u(16)) {
                    Text(error).font(.ui(size: u(17))).accessibilityIdentifier("bili-video-search-error")
                    Action("重试", "arrow.clockwise") {
                        if let request { self.request = SearchRequest(keyword: request.keyword, page: request.page) }
                    }
                }
            } else if let request {
                HStack(spacing: u(14)) {
                    Text("\(total) 个视频 · 第 \(request.page) / \(max(1, pages)) 页")
                        .font(.ui(size: u(16))).foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Action("上一页", "chevron.left") { self.request = SearchRequest(keyword: request.keyword, page: request.page - 1) }
                        .disabled(request.page <= 1)
                    Action("下一页", "chevron.right") { self.request = SearchRequest(keyword: request.keyword, page: request.page + 1) }
                        .disabled(request.page >= pages)
                }
            }
            if results.isEmpty {
                Text(request == nil ? "输入关键词查找视频，也可以粘贴 BV 号直接打开。" : (loading || error != nil ? "" : "没有找到相关视频"))
                    .font(.ui(size: u(19))).foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: u(185)), spacing: u(18))], spacing: u(18)) {
                        ForEach(results) { video in
                            Button { selection = BiliVideoSelection(id: video.bvid) } label: {
                                VStack(alignment: .leading, spacing: u(8)) {
                                    ZStack(alignment: .bottomTrailing) {
                                        cover(video.cover)
                                            .aspectRatio(16 / 9, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: u(17)))
                                        Text(video.duration).font(.ui(size: u(11), weight: .medium))
                                            .padding(u(7)).background(.black.opacity(0.65), in: Capsule()).padding(u(8))
                                    }
                                    Text(video.title).font(.ui(size: u(16), weight: .semibold)).lineLimit(2)
                                        .frame(maxWidth: .infinity, minHeight: u(40), alignment: .topLeading)
                                    Text(video.author).font(.ui(size: u(12))).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                                }.padding(u(12))
                                    .controlGlass(in: RoundedRectangle(cornerRadius: u(26), style: .continuous))
                            }.buttonStyle(CollectionCardStyle()).focusEffectDisabled()
                                .accessibilityIdentifier("bili-video-" + video.bvid)
                        }
                    }.padding(u(10))
                }
                #if os(tvOS)
                .focusSection()
                #endif
            }
        }
        .task(id: request) {
            guard let request else { return }
            loading = true; error = nil; results = []
            do {
                let response = try await api.searchVideos(request.keyword, page: request.page)
                try Task.checkCancellation()
                var seen = Set<String>()
                results = response.result.filter { seen.insert($0.id).inserted }
                pages = response.numPages; total = response.numResults
                loading = false
            } catch {
                guard !Task.isCancelled else { return }
                loading = false; self.error = error.localizedDescription
            }
        }
        #if os(macOS)
        .sheet(item: $selection) { video in BiliVideoScreen(bvid: video.id, api: api) { selection = nil } }
        #else
        .fullScreenCover(item: $selection) { video in BiliVideoScreen(bvid: video.id, api: api) { selection = nil } }
        #endif
    }
    private func submit() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let bvid = BiliVideo.identifier(from: text) {
            selection = BiliVideoSelection(id: bvid)
        } else { request = SearchRequest(keyword: String(text.prefix(100))) }
    }
    @ViewBuilder private func cover(_ url: URL?) -> some View {
        AsyncImage(url: url) { image in image.resizable().aspectRatio(contentMode: .fill) } placeholder: {
            Rectangle().fill(.white.opacity(0.08))
                .overlay { Image(systemName: "play.rectangle").font(.ui(size: u(35))) }
        }
    }
}

struct BiliVideoScreen: View {
    let bvid: String
    let api: BiliAPI
    let close: () -> Void
    @State private var detail: BiliVideoDetail?
    @State private var error: String?
    @State private var attempt = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let detail {
                BiliVideoPlayer(detail: detail, api: api, close: close)
            } else {
                VStack(spacing: u(22)) {
                    if let error {
                        Text(error).font(.ui(size: u(18)))
                        Action("重试", "arrow.clockwise") { attempt += 1 }
                    } else {
                        ProgressView().tint(.white)
                        Text("正在打开视频…").font(.ui(size: u(18)))
                    }
                    Action("返回搜索", "chevron.backward", perform: close)
                }.padding(u(32))
                #if os(tvOS)
                .onExitCommand(perform: close)
                #endif
            }
        }
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        .task(id: attempt) {
            error = nil
            do {
                let value = try await api.video(bvid)
                try Task.checkCancellation()
                guard !value.pages.isEmpty else { throw BiliError.unsupportedVideo }
                detail = value
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        #if os(macOS)
        .frame(minWidth: 900, minHeight: 600)
        #endif
    }
}

struct BiliVideoPlayer: View {
    let detail: BiliVideoDetail
    let api: BiliAPI
    let close: () -> Void
    private let cards: [PlaybackCarouselItem]
    @State private var lineup: BiliPartLineup
    @State private var player = AVPlayer()
    @State private var ready = false
    @State private var error: String?
    @State private var attempt = 0
    @State private var track = ChannelSlide()
    @State private var paused = false
    @State private var elapsed = 0.0
    @State private var duration = 0.0
    @State private var seeking = false
    @State private var seekPreview = 0.0
    @State private var seekOrigin: Double?
    @State private var seekVerticalLock = false
    @State private var badgeVisible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    #if !os(tvOS)
    @GestureState private var dragging = false
    #endif

    init(detail: BiliVideoDetail, api: BiliAPI, close: @escaping () -> Void) {
        self.detail = detail; self.api = api; self.close = close
        // The metadata loader rejects empty videos before creating this player.
        _lineup = State(initialValue: BiliPartLineup(detail.pages)!)
        cards = detail.pages.map { PlaybackCarouselItem(title: "P\($0.page)  " + $0.part,
            imageURL: BiliVideo.coverURL($0.first_frame) ?? BiliVideo.coverURL(detail.pic)) }
    }
    private var part: BiliVideoDetail.Part { lineup.current }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            NativePlayer(player: player).ignoresSafeArea().allowsHitTesting(false)
            #if os(tvOS)
            RemoteInput(slide: slide, change: change, confirm: confirm)
                .ignoresSafeArea().onPlayPauseCommand(perform: togglePlayback)
            #else
            Color.clear.contentShape(Rectangle()).onTapGesture(perform: confirm)
            #endif
            if !ready {
                VStack(spacing: u(18)) {
                    Text(detail.title).font(.ui(size: u(25), weight: .semibold)).lineLimit(2)
                    Text("P\(part.page)  " + part.part).font(.ui(size: u(18)))
                    if let error {
                        Text(error).font(.ui(size: u(17))).accessibilityIdentifier("bili-vod-error")
                        #if os(tvOS)
                        Text("按中间键重试，方向键切换分 P").font(.ui(size: u(15)))
                        #else
                        Action("重试", "arrow.clockwise") { reload() }
                        #endif
                    } else {
                        ProgressView().tint(.white)
                        Text("正在加载视频…").font(.ui(size: u(17))).accessibilityIdentifier("bili-vod-loading")
                    }
                    #if !os(tvOS)
                    Action("返回搜索", "chevron.backward", perform: close)
                    #endif
                }.padding(u(30)).background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: u(30)))
                    #if os(tvOS)
                    .allowsHitTesting(false)
                    #endif
            } else if paused && !seeking {
                Image(systemName: "pause.fill").font(.ui(size: u(30)))
                    .padding(u(22)).background(.ultraThinMaterial, in: Circle()).allowsHitTesting(false)
            }
            #if os(macOS) || os(iOS)
            VStack {
                HStack {
                    Action("返回", "chevron.backward", perform: back)
                    Spacer()
                    Action("分 P", "rectangle.stack") { showParts() }
                    Action("进度", "slider.horizontal.3") { showProgress() }
                    Action(paused ? "继续" : "暂停", paused ? "play.fill" : "pause.fill", perform: togglePlayback)
                }
                Spacer()
            }.padding(u(20))
            #endif
        }
        .overlay(alignment: .topTrailing) {
            if badgeVisible && !track.isVisible && !seeking {
                VStack(alignment: .trailing, spacing: u(8)) {
                    Text("P\(part.page) / \(lineup.count)  " + part.part).font(.ui(size: u(18), weight: .semibold)).lineLimit(1)
                    Text("上滑展开分 P · 方向键切换 · 中间键打开进度")
                        .font(.ui(size: u(14))).foregroundStyle(.white.opacity(0.75))
                }.padding(u(18)).controlGlass(in: RoundedRectangle(cornerRadius: u(24)))
                    .padding(u(24)).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if seeking {
                progressPanel.padding(u(24))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if track.isVisible {
                PlaybackCarousel(items: cards, currentIndex: lineup.index, switchTitle: "切换分 P", currentSymbol: "play.fill",
                    titleIdentifier: "bili-part-preview-title", track: $track, browse: browse, confirm: confirm)
                    .padding(.bottom, u(12))
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    #if os(tvOS)
                    .allowsHitTesting(false)
                    #endif
            }
        }
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain).accessibilityIdentifier("bili-vod-screen")
        .animation(reduceMotion ? nil : .easeOut(duration: 0.19), value: track.isVisible)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.19), value: seeking)
        .onAppear { if lineup.count > 1 { showParts() } }
        .task(id: attempt) {
            badgeVisible = true
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            badgeVisible = false
        }
        .task(id: attempt) {
            ready = false; error = nil
            player.pause(); player.replaceCurrentItem(with: nil)
            let requestedPart = part
            do {
                let source = try await api.videoSource(detail.bvid, cid: requestedPart.cid)
                try Task.checkCancellation()
                let asset = AVURLAsset(url: source.url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true, "AVURLAssetHTTPHeaderFieldsKey": [
                    "Referer": "https://www.bilibili.com/", "User-Agent": "Mozilla/5.0 LumaDialTV/1.0"
                ]])
                let length = try await withTaskCancellationHandler { try await asset.load(.duration) } onCancel: { asset.cancelLoading() }
                try Task.checkCancellation()
                guard length.seconds.isFinite, length.seconds > 0 else { throw BiliError.unsupportedVideo }
                duration = length.seconds
                let item = AVPlayerItem(asset: asset)
                player.replaceCurrentItem(with: item)
                let success = await Playback.start(player, item: item)
                guard !Task.isCancelled, player.currentItem === item, requestedPart.cid == part.cid else { return }
                guard success else { player.pause(); throw BiliError.service(-1, "视频连接失败，请重试") }
                ready = true
                biliVODLog.info("Ready part=\(requestedPart.page, privacy: .public) duration=\(item.duration.seconds, privacy: .public) seekableRanges=\(item.seekableTimeRanges.count, privacy: .public)")
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            let seconds = player.currentTime().seconds
            if ready && seconds.isFinite {
                elapsed = seconds
                if seeking && seekOrigin == nil { seekPreview = seconds }
            }
        }
        .onReceive(player.publisher(for: \.timeControlStatus).receive(on: RunLoop.main)) { state in
            paused = state == .paused && ready
            biliVODLog.info("State=\(state.rawValue, privacy: .public) position=\(player.currentTime().seconds, privacy: .public) duration=\(player.currentItem?.duration.seconds ?? 0, privacy: .public)")
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification)) { event in
            guard let item = event.object as? AVPlayerItem, item === player.currentItem else { return }
            player.pause(); ready = false; error = "视频播放中断，请重试。"
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { event in
            guard let item = event.object as? AVPlayerItem, item === player.currentItem else { return }
            if lineup.count > 1 { showParts() } else { showProgress() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { seekOrigin = nil; seekVerticalLock = false; track = ChannelSlide(); seeking = false }
        }
        .onDisappear { player.pause(); player.replaceCurrentItem(with: nil) }
        #if !os(iOS)
        .onExitCommand(perform: back)
        #endif
        #if !os(tvOS)
        .simultaneousGesture(DragGesture(minimumDistance: 12)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { slide(.moved($0.translation)) }
            .onEnded { slide(.released($0.translation, velocity: $0.velocity.width)) })
        .onChange(of: dragging) { _, active in if !active && (track.isDragging || seekOrigin != nil) { slide(.cancelled) } }
        #endif
    }

    private var progressPanel: some View {
        VStack(spacing: u(14)) {
            HStack {
                Text("P\(part.page)  " + part.part).lineLimit(1)
                Spacer()
                Text("\(time(seekPreview)) / \(time(duration))").monospacedDigit()
                    .accessibilityIdentifier("bili-vod-progress-time")
            }.font(.ui(size: u(17), weight: .medium))
            ProgressView(value: min(max(0, seekPreview), duration), total: max(1, duration)).tint(.white)
            #if os(tvOS)
            Text("左右按键调整 10 秒 · 左右滑动定位 · 中间键收起")
                .font(.ui(size: u(14))).foregroundStyle(.white.opacity(0.75))
            #else
            HStack(spacing: u(18)) {
                Action("后退 10 秒", "gobackward.10") { seek(by: -10) }
                Action("前进 10 秒", "goforward.10") { seek(by: 10) }
                Action("完成", "checkmark") { seeking = false }
            }
            #endif
        }.padding(u(24)).controlGlass(in: RoundedRectangle(cornerRadius: u(28)))
            .accessibilityIdentifier("bili-vod-progress")
    }
    private func time(_ seconds: Double) -> String {
        let seconds = Int(seconds.isFinite ? max(0, seconds) : 0)
        return seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
    private func showParts() {
        seeking = false; seekOrigin = nil
        track = ChannelSlide(); track.step(0, at: CACurrentMediaTime(), reduceMotion: reduceMotion)
    }
    private func showProgress() {
        guard ready else { return }
        track = ChannelSlide(); seekPreview = elapsed; seekOrigin = nil; seeking = true
    }
    private func back() {
        if track.isVisible { track = ChannelSlide() }
        else if seeking { seeking = false; seekOrigin = nil }
        else { close() }
    }
    private func confirm() {
        if track.isVisible {
            let next = lineup.offset(by: track.nearest(at: CACurrentMediaTime()))
            track = ChannelSlide()
            if next.index != lineup.index { tune(next) }
            else if error != nil { reload() }
        } else if error != nil { reload() }
        else if seeking { seeking = false; seekOrigin = nil }
        else { showProgress() }
    }
    private func change(_ direction: ChannelLineup.Direction) {
        if seeking { seek(by: direction == .next ? 10 : -10) }
        else if lineup.count > 1 { tune(lineup.offset(by: direction == .next ? 1 : -1)) }
    }
    private func tune(_ next: BiliPartLineup) {
        guard next.index != lineup.index else { return }
        lineup = next; reload()
    }
    private func reload() {
        player.pause(); player.replaceCurrentItem(with: nil)
        track = ChannelSlide(); seeking = false; seekOrigin = nil; seekVerticalLock = false
        ready = false; paused = false; error = nil; elapsed = 0; duration = 0; attempt += 1
    }
    private func browse(_ offset: Int) { track.step(offset, at: CACurrentMediaTime(), reduceMotion: reduceMotion) }
    private func togglePlayback() {
        guard ready else { return }
        if elapsed >= duration - 0.5 { player.seek(to: .zero); player.play() }
        else if player.timeControlStatus == .paused { player.play() }
        else { player.pause() }
    }
    private func seek(by seconds: Double) { seek(to: elapsed + seconds) }
    private func seek(to seconds: Double) {
        guard ready else { return }
        let target = min(max(0, seconds), max(0, duration - 0.1))
        seekPreview = target; elapsed = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    private func slide(_ event: SlideEvent) {
        if seekVerticalLock {
            switch event { case .released, .cancelled: seekVerticalLock = false; default: break }
            return
        }
        if seeking {
            switch event {
            case .moved(let delta):
                if abs(delta.height) > max(u(40), abs(delta.width) * 1.25) {
                    seekVerticalLock = true
                    if delta.height < 0 { showParts() } else { seeking = false; seekOrigin = nil }
                    return
                }
                if seekOrigin == nil { seekOrigin = elapsed }
                seekPreview = min(max(0, (seekOrigin ?? elapsed) + Double(delta.width / u(600)) * min(600, max(60, duration))), max(0, duration - 0.1))
            case .released, .cancelled:
                if seekOrigin != nil { seek(to: seekPreview); seekOrigin = nil }
            }
            return
        }
        let now = CACurrentMediaTime()
        #if os(tvOS)
        let pitch = u(276)
        #else
        let pitch = u(230)
        #endif
        switch event {
        case .moved(let delta): track.drag(delta, pitch: pitch, at: now)
        case .released(let delta, let velocity):
            track.drag(delta, pitch: pitch, at: now)
            track.release(velocity: velocity, pitch: pitch, at: now, reduceMotion: reduceMotion)
        case .cancelled: track.release(velocity: 0, pitch: pitch, at: now, reduceMotion: reduceMotion)
        }
    }
}
