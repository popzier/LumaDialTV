import SwiftUI
import AVKit

enum SlideEvent {
    case moved(CGSize), released(CGSize, velocity: CGFloat), cancelled
}

struct PlayerScreen: View {
    @State var lineup: ChannelLineup
    let close: () -> Void
    @State private var player = AVPlayer()
    @State private var failure = false
    @State private var connecting = false
    @State private var paused = false
    @State private var attempt = 0
    @State private var showingChannel = false
    @State private var track = ChannelSlide()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if !os(tvOS)
    @GestureState private var dragging = false
    #endif

    private var channel: Channel { lineup.current }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if failure {
                VStack(spacing: u(18)) {
                    Image(systemName: "exclamationmark.triangle").font(.ui(size: u(34))).foregroundStyle(Color.warning)
                    Text(channel.title).font(.ui(size: u(24), weight: .bold))
                    Text("暂时无法播放，请检查线路或尝试其他订阅。").font(.ui(size: u(17))).foregroundStyle(.white.opacity(0.72))
                    #if os(tvOS)
                    Action(track.isVisible ? "确认换台" : "重试", track.isVisible ? "checkmark" : "arrow.clockwise", primary: true) {
                        if track.isVisible { confirmPreview() } else { reload() }
                    }
                    #else
                    HStack(spacing: u(16)) {
                        Action("返回频道", "chevron.backward", perform: back)
                        Action("重试", "arrow.clockwise", primary: true) { reload() }
                    }
                    #endif
                }
                #if os(tvOS)
                .onMoveCommand { direction in
                    if direction == .right { switchDirectly(.next) }
                    if direction == .left { switchDirectly(.previous) }
                    if direction == .up { switchDirectly(.next) }
                    if direction == .down { switchDirectly(.previous) }
                }
                #endif
            } else {
                NativePlayer(player: player)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                #if os(tvOS)
                RemoteInput(slide: slide, change: switchDirectly, confirm: confirmPreview)
                    .ignoresSafeArea()
                    .onPlayPauseCommand(perform: togglePlayback)
                #else
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(perform: togglePlayback)
                    .accessibilityLabel(paused ? "继续播放" : "暂停")
                    .accessibilityAddTraits(.isButton)
                #endif
                #if os(macOS)
                VStack {
                    HStack {
                        Action(channel.title, "chevron.backward", perform: back)
                            .background(.black.opacity(0.35), in: Capsule())
                        Spacer()
                    }.padding(20)
                    Spacer()
                }
                #endif
                if paused {
                    Image(systemName: "pause.fill")
                        .font(.ui(size: u(26), weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: u(64), height: u(64))
                        .background(.regularMaterial, in: Circle())
                        .accessibilityLabel("已暂停")
                        .allowsHitTesting(false)
                }
                if connecting {
                    Text("正在连接 \(channel.title)…")
                        .font(.ui(size: u(17), weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, u(18)).padding(.vertical, u(10))
                        .background(.thinMaterial, in: Capsule())
                        .offset(y: u(80))
                        .allowsHitTesting(false)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if showingChannel && !failure && !track.isVisible {
                channelBadge
                    .padding(u(24))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if track.isVisible {
                ChannelCarousel(lineup: lineup, track: $track, browse: browse, confirm: confirmPreview)
                    .padding(.bottom, u(12))
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    #if os(tvOS)
                    .allowsHitTesting(false)
                    #endif
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.19), value: track.isVisible)
        .task(id: attempt) {
            guard lineup.count > 1 else { return }
            showingChannel = true
            do { try await Task.sleep(for: .seconds(attempt == 0 ? 3 : 2)) } catch { return }
            withAnimation(.easeOut(duration: 0.2)) { showingChannel = false }
        }
        .task(id: attempt) {
            guard !Task.isCancelled else { return }
            let playing = channel
            let item = AVPlayerItem(url: playing.url)
            player.replaceCurrentItem(with: item)
            let hint = Task { @MainActor in
                try await Task.sleep(for: .seconds(1))
                if !Task.isCancelled && player.currentItem === item { connecting = true }
            }
            defer { hint.cancel() }
            let ok = await Playback.start(player, item: item)
            guard !Task.isCancelled, player.currentItem === item else { return }
            connecting = false
            hint.cancel()
            if !ok { failure = true; player.pause(); return }
            await ChannelStills.shared.capture(playing, player: player, item: item)
        }
        .onReceive(player.publisher(for: \.timeControlStatus).receive(on: RunLoop.main)) { status in
            paused = status == .paused && player.currentItem?.status == .readyToPlay
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification)) { event in
            if let item = event.object as? AVPlayerItem, player.currentItem === item { failure = true; player.pause() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { event in
            if let item = event.object as? AVPlayerItem, player.currentItem === item { close() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancelPreview() }
        }
        .onDisappear {
            cancelPreview()
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
        #if os(iOS)
        .overlay(alignment: .top) { Action("返回", "chevron.backward", perform: back).padding(.top, 36) }
        #else
        .onExitCommand(perform: back)
        #endif
        #if !os(tvOS)
        .simultaneousGesture(DragGesture(minimumDistance: 12)
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { slide(.moved($0.translation)) }
            .onEnded { slide(.released($0.translation, velocity: $0.velocity.width)) })
        .onChange(of: dragging) { _, active in if !active && track.isDragging { slide(.cancelled) } }
        #endif
    }

    private func slide(_ event: SlideEvent) {
        guard lineup.count > 1 else { return }
        let now = CACurrentMediaTime()
        // Card size and gesture sensitivity are independent. The remote
        // reports indirect touch travel in the coordinate space of the TV.
        #if os(tvOS)
        let pitch = u(276)
        #else
        let pitch = u(230)
        #endif
        switch event {
        case .moved(let delta):
            track.drag(delta, pitch: pitch, at: now)
        case .released(let delta, let velocity):
            track.drag(delta, pitch: pitch, at: now)
            track.release(velocity: velocity, pitch: pitch, at: now, reduceMotion: reduceMotion)
        case .cancelled:
            track.release(velocity: 0, pitch: pitch, at: now, reduceMotion: reduceMotion)
        }
    }

    private func browse(_ amount: Int) {
        guard lineup.count > 1 else { return }
        track.step(amount, at: CACurrentMediaTime(), reduceMotion: reduceMotion)
    }

    private func back() {
        if track.isVisible { cancelPreview() }
        else { close() }
    }

    private func cancelPreview() {
        track = ChannelSlide()
    }

    private func confirmPreview() {
        guard track.isVisible else { return }
        tune(lineup.offset(by: track.nearest(at: CACurrentMediaTime())))
    }

    private func switchDirectly(_ direction: ChannelLineup.Direction) {
        // Directional clicks always step from the on-air channel, even during a glide.
        guard lineup.count > 1 else { return }
        tune(lineup.offset(by: direction == .next ? 1 : -1))
    }

    private func tune(_ target: ChannelLineup) {
        guard target.index != lineup.index else { cancelPreview(); return }
        lineup = target
        reload()
    }

    private func togglePlayback() {
        #if !os(tvOS)
        if track.isVisible { cancelPreview(); return }
        #endif
        guard player.currentItem?.status == .readyToPlay else { return }
        if player.timeControlStatus == .paused { player.play() }
        else { player.pause() }
    }

    private func reload() {
        cancelPreview()
        player.pause()
        player.replaceCurrentItem(with: nil)
        paused = false
        connecting = false
        failure = false
        attempt += 1
    }

    private var channelBadge: some View {
        let label = HStack(spacing: u(14)) {
            Text(channel.title).font(.ui(size: u(18), weight: .semibold)).lineLimit(1)
            Text("\(lineup.index + 1) / \(lineup.count)").monospacedDigit().foregroundStyle(.secondary)
            if attempt == 0 {
                #if os(tvOS)
                Label("上滑展开，左右选台", systemImage: "hand.draw")
                Label("按方向键换台", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                #else
                Label("左右拖动选台，点按确认", systemImage: "arrow.left.arrow.right")
                #endif
            }
        }
        .font(.ui(size: u(15), weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, u(18)).padding(.vertical, u(10))
        .environment(\.colorScheme, .dark)

        return Group {
            if #available(tvOS 26, macOS 26, iOS 26, *) {
                label.glassEffect(.regular, in: Capsule())
            } else {
                label.background(.regularMaterial, in: Capsule())
            }
        }
    }
}

private struct ChannelCarousel: View {
    let lineup: ChannelLineup
    @Binding var track: ChannelSlide
    let browse: (Int) -> Void
    let confirm: () -> Void
    var body: some View {
        PlaybackCarousel(items: (0..<lineup.count).map { index in
            let channel = lineup.offset(by: index - lineup.index).current
            return PlaybackCarouselItem(title: channel.title, imageURL: nil, channel: channel)
        }, currentIndex: lineup.index, track: $track, browse: browse, confirm: confirm)
    }
}

struct PlaybackCarouselItem {
    let title: String
    let imageURL: URL?
    var channel: Channel? = nil
}

struct PlaybackCarousel: View {
    static var pitch: CGFloat { u(182) }
    let items: [PlaybackCarouselItem]
    let currentIndex: Int
    var switchTitle = "换台"
    var currentSymbol = "dot.radiowaves.left.and.right"
    var titleIdentifier = "preview-title"
    @Binding var track: ChannelSlide
    let browse: (Int) -> Void
    let confirm: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        TimelineView(.animation(paused: !track.isGliding)) { _ in
            let now = CACurrentMediaTime()
            let position = track.position(at: now)
            let center = Int(position.rounded())
            let target = index(for: center)
            VStack(spacing: u(9)) {
                strip(position: position, center: center)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: u(21), style: .continuous)
                        if reduceTransparency {
                            shape.fill(Color.night)
                        } else if #available(tvOS 26, macOS 26, iOS 26, *) {
                            Color.clear.glassEffect(.regular, in: shape)
                        } else {
                            shape.fill(.regularMaterial)
                        }
                    }
                    .padding(.horizontal, u(16))
                #if os(tvOS)
                HStack(spacing: u(14)) {
                    Text("\(target + 1) / \(items.count)").monospacedDigit()
                    Label(target == currentIndex ? "按中间收起" : "按中间" + switchTitle, systemImage: "circle.circle")
                    Label("下滑收起", systemImage: "chevron.down")
                }
                .font(.ui(size: u(15), weight: .medium))
                .padding(.horizontal, u(16)).padding(.vertical, u(7))
                .background {
                    if reduceTransparency {
                        Capsule().fill(Color.night)
                    } else if #available(tvOS 26, *) {
                        Color.clear.glassEffect(.regular, in: Capsule())
                    } else {
                        Capsule().fill(.regularMaterial)
                    }
                }
                #endif
            }
            .onChange(of: track.finished(at: now), initial: true) { _, done in
                if done { track.finish(at: CACurrentMediaTime()) }
            }
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    private func index(for offset: Int) -> Int {
        (currentIndex + offset % items.count + items.count) % items.count
    }

    private func strip(position: CGFloat, center: Int) -> some View {
        GeometryReader { area in
            let radius = Int(ceil(area.size.width / (2 * Self.pitch))) + 1
            // Use unwrapped slots as identities. A card at the seam must keep
            // moving with the finger instead of animating across the whole row.
            ZStack {
                ForEach((center - radius)...(center + radius), id: \.self) { slot in
                    let distance = CGFloat(slot) - position
                    let cardIndex = index(for: slot)
                    let card = items[cardIndex]
                    let selected = slot == center
                    let emphasis = max(0, 1 - abs(distance))
                    let edge = CGFloat(items.count) * 0.5
                    let visibility = min(1, max(0, edge + 0.5 - abs(distance)))
                    if visibility > 0 {
                        tile(card, index: cardIndex, selected: selected, emphasis: emphasis)
                            .contentShape(Rectangle())
                            #if !os(tvOS)
                            .onTapGesture { if selected { confirm() } else { browse(slot - center) } }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(card.title)
                            .accessibilityHint(selected ? "确认选择" : "预览")
                            .accessibilityIdentifier(selected ? "channel-preview-center" : "channel-preview-side")
                            #endif
                            .opacity(visibility * (0.86 + 0.14 * emphasis))
                            .position(x: area.size.width / 2 + distance * Self.pitch, y: area.size.height / 2)
                    }
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
        .frame(height: u(140))
        .mask(LinearGradient(stops: [
            .init(color: .clear, location: 0), .init(color: .black, location: 0.07),
            .init(color: .black, location: 0.93), .init(color: .clear, location: 1)
        ], startPoint: .leading, endPoint: .trailing))
        .clipped()
    }

    private func tile(_ card: PlaybackCarouselItem, index: Int, selected: Bool, emphasis: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: u(11), style: .continuous)
        return VStack(spacing: u(7)) {
            Group {
                if let channel = card.channel { ChannelStill(channel: channel) }
                else {
                    AsyncImage(url: card.imageURL) { image in image.resizable().scaledToFill() } placeholder: {
                        Color.night.overlay { Image(systemName: "play.rectangle").foregroundStyle(.secondary) }
                    }
                }
            }
                .frame(width: u(160), height: u(90))
                .background(Color.night.overlay { Image(systemName: "tv").foregroundStyle(.secondary) })
                .clipShape(shape)
                .compositingGroup()
                .padding(u(3))
                .overlay {
                    RoundedRectangle(cornerRadius: u(14), style: .continuous)
                        .strokeBorder(.white.opacity(emphasis), lineWidth: u(2.6))
                }
            HStack(spacing: u(5)) {
                if index == currentIndex {
                    Image(systemName: currentSymbol)
                        .foregroundStyle(.white)
                        .accessibilityLabel("正在播放")
                }
                Text(card.title)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityIdentifier(selected ? titleIdentifier : "side-title")
            }
            .font(.ui(size: u(15), weight: .semibold))
            .frame(width: u(164), height: u(20))
        }
    }
}

#if os(macOS)
struct NativePlayer: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}
#else
struct NativePlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let view = AVPlayerViewController()
        view.requiresLinearPlayback = true
        view.showsPlaybackControls = false
        view.player = player
        #if os(tvOS)
        view.playbackControlsIncludeTransportBar = false
        view.isSkipForwardEnabled = false
        view.isSkipBackwardEnabled = false
        view.view.isUserInteractionEnabled = false
        #endif
        return view
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
}
#endif

#if os(tvOS)
/// Keep focus on one surface for the lifetime of the player. In particular,
/// selecting a card must not depend on a tap recognizer winning against AVKit
/// or on a new focus update after every swipe.
struct RemoteInput: UIViewRepresentable {
    let slide: (SlideEvent) -> Void
    let change: (ChannelLineup.Direction) -> Void
    let confirm: () -> Void

    func makeUIView(context: Context) -> Pad { Pad(input: self) }
    func updateUIView(_ view: Pad, context: Context) { view.input = self }

    final class Pad: UIView {
        var input: RemoteInput
        private let pan = UIPanGestureRecognizer()
        override var canBecomeFocused: Bool { true }

        init(input: RemoteInput) {
            self.input = input
            super.init(frame: .zero)
            pan.addTarget(self, action: #selector(track(_:)))
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            pan.allowedPressTypes = []
            pan.cancelsTouchesInView = false
            addGestureRecognizer(pan)
        }

        required init?(coder: NSCoder) { nil }

        @objc private func track(_ pan: UIPanGestureRecognizer) {
            let point = pan.translation(in: self)
            let delta = CGSize(width: point.x, height: point.y)
            switch pan.state {
            case .began, .changed: input.slide(.moved(delta))
            case .ended: input.slide(.released(delta, velocity: pan.velocity(in: self).x))
            case .cancelled, .failed: input.slide(.cancelled)
            default: break
            }
        }

        private func handles(_ press: UIPress) -> Bool {
            switch press.type {
            case .select, .leftArrow, .rightArrow, .upArrow, .downArrow: true
            default: false
            }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let buttons = presses.filter(handles)
            if !buttons.isEmpty {
                // A click can arrive before the finger leaves the pad. Cancel
                // that pan so the trailing touch-up cannot reopen the strip.
                pan.isEnabled = false
                for button in buttons {
                    switch button.type {
                    case .select: input.confirm()
                    case .leftArrow, .downArrow: input.change(.previous)
                    case .rightArrow, .upArrow: input.change(.next)
                    default: break
                    }
                }
            }
            let other = presses.subtracting(buttons)
            if !other.isEmpty { super.pressesBegan(other, with: event) }
        }

        override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let other = presses.filter { !handles($0) }
            if !other.isEmpty { super.pressesChanged(other, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let other = finish(presses)
            if !other.isEmpty { super.pressesEnded(other, with: event) }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let other = finish(presses)
            if !other.isEmpty { super.pressesCancelled(other, with: event) }
        }

        private func finish(_ presses: Set<UIPress>) -> Set<UIPress> {
            let other = presses.filter { !handles($0) }
            if other.count != presses.count { pan.isEnabled = true }
            return other
        }
    }
}
#endif

@MainActor
enum Playback {
    static func start(_ player: AVPlayer, item: AVPlayerItem) async -> Bool {
        player.play()
        let deadline = ContinuousClock.now.advanced(by: .seconds(30))
        var attemptedStart = false
        while !Task.isCancelled && player.currentItem === item {
            if item.status == .failed || ContinuousClock.now > deadline { return false }
            // Immediately after replacement the player can still report the
            // preceding channel's playback state while this item is loading.
            if item.status == .readyToPlay && player.timeControlStatus == .playing { return true }
            if item.status == .readyToPlay && !attemptedStart {
                attemptedStart = true
                player.playImmediately(atRate: 1)
            }
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return false }
        }
        return false
    }
}
