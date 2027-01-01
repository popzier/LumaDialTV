import SwiftUI
import AVKit

func u(_ points: CGFloat) -> CGFloat {
    #if os(tvOS)
    return points * 1.65
    #else
    return points
    #endif
}

extension Color {
    init(rgb: Int) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let sea = Color(rgb: 0x17181B)
    static let ink = Color(rgb: 0x17181B)
    static let night = Color(rgb: 0x0C1120)
    static let muted = Color(rgb: 0x65676C)
    static let warning = Color(rgb: 0xB34D35)
}

struct Backdrop: View {
    @StateObject private var motion = DesktopMotion()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(rgb: 0xDADCE0)
            if motion.available {
                DesktopVideo(player: motion.player)
                    .allowsHitTesting(false)
                Color.white.opacity(0.10)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onAppear { motion.setPlaying(scenePhase == .active && !reduceMotion) }
        .onDisappear { motion.setPlaying(false) }
        .onChange(of: scenePhase) { _, phase in motion.setPlaying(phase == .active && !reduceMotion) }
        .onChange(of: reduceMotion) { _, reduced in motion.setPlaying(scenePhase == .active && !reduced) }
    }
}

@MainActor
private final class DesktopMotion: ObservableObject {
    let player = AVQueuePlayer()
    let available: Bool
    private var looper: AVPlayerLooper?

    init() {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        if let url = Bundle.main.url(forResource: "DesktopBackdrop", withExtension: "mov") {
            available = true
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        } else { available = false }
    }

    func setPlaying(_ active: Bool) {
        if active { player.play() } else { player.pause() }
    }
}

#if os(macOS)
private struct DesktopVideo: NSViewRepresentable {
    let player: AVPlayer
    final class Surface: NSView {
        let video = AVPlayerLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            video.videoGravity = .resizeAspectFill
            layer?.addSublayer(video)
        }
        required init?(coder: NSCoder) { nil }
        override func layout() { super.layout(); video.frame = bounds }
    }
    func makeNSView(context: Context) -> Surface {
        let view = Surface()
        view.video.player = player
        return view
    }
    func updateNSView(_ view: Surface, context: Context) {}
    static func dismantleNSView(_ view: Surface, coordinator: ()) { view.video.player = nil }
}
#else
private struct DesktopVideo: UIViewRepresentable {
    let player: AVPlayer
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var video: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.video.videoGravity = .resizeAspectFill
        view.video.player = player
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: Surface, context: Context) {}
    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.video.player = nil }
}
#endif

struct GlassGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            GlassEffectContainer(spacing: u(8)) { content() }
        } else { content() }
    }
}

enum SectionTab: String, Identifiable, CaseIterable {
    case all = "直播", bilibili = "哔哩哔哩", starred = "收藏", sources = "订阅源"
    var id: Self { self }
}

struct GlassTabs: View {
    @Binding var tab: SectionTab
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedTab: SectionTab?

    // The tab bar draws a single moving capsule. The standard tvOS button
    // style would also draw its own, larger focus background.
    private struct TabStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
        }
    }

    private var items: some View {
        HStack(spacing: u(3)) {
            ForEach(SectionTab.allCases) { page in
                let selected = tab == page
                let focus = page == focusedTab
                Button {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.32)) { tab = page }
                } label: {
                    HStack(spacing: u(6)) {
                        if page == .all {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .accessibilityHidden(true)
                        }
                        Text(page.rawValue).lineLimit(1).fixedSize()
                    }
                    .font(.ui(size: u(18), weight: .semibold))
                    .foregroundStyle(Color.white.opacity(selected || focus ? 1 : 0.70))
                    .frame(minWidth: u(page == .all ? 100 : 86), minHeight: u(42))
                    .contentShape(Capsule())
                    .background {
                        if (focusedTab ?? tab) == page {
                            Capsule().fill(.white.opacity(focus ? 0.24 : 0.12))
                                .matchedGeometryEffect(id: "activeTab", in: selection)
                                .shadow(color: .black.opacity(focus ? 0.18 : 0), radius: u(4), y: u(2))
                        }
                    }
                }
                .buttonStyle(TabStyle())
                .focusEffectDisabled()
                .focused($focusedTab, equals: page)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(u(5)).fixedSize()
        #if os(tvOS)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focusedTab)
        .onChange(of: focusedTab) { previous, page in
            guard let page, tab != page else { return }
            // Returning from the grid should land on the current tab.
            if previous == nil { focusedTab = tab }
            else { tab = page }
        }
        #endif
    }

    var body: some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            items.controlGlass(in: Capsule())
        } else {
            items.background(.thinMaterial, in: Capsule())
        }
    }
}

struct Mark: View {
    var body: some View {
        Image("BrandMark")
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

struct Artwork: View {
    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: u(25), style: .continuous)
                    .fill(.white.opacity(index == 2 ? 0.38 : 0.16))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: u(25)))
                    .overlay(RoundedRectangle(cornerRadius: u(25)).strokeBorder(.white.opacity(0.72)))
                    .shadow(color: .black.opacity(0.08), radius: u(18), y: u(12))
                    .rotationEffect(.degrees(Double(2 - index) * 8 - 4))
                    .offset(x: u(CGFloat(2 - index) * 16), y: u(CGFloat(2 - index) * -20))
            }
            Image(systemName: "play.fill")
                .font(.ui(size: u(34), weight: .medium))
                .foregroundStyle(Color.ink)
                .frame(width: u(86), height: u(86))
                .background(.white.opacity(0.3), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.8)))
        }
        .aspectRatio(1.6, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct TileStyle: ButtonStyle {
    var selected = false
    var primary = false
    var radius: CGFloat = 19
    var bordered = true
    func makeBody(configuration: Configuration) -> some View {
        Face(content: configuration.label, pressed: configuration.isPressed, style: self)
    }

    private struct Face: View {
        let content: ButtonStyleConfiguration.Label
        let pressed: Bool
        let style: TileStyle
        @Environment(\.isFocused) private var focused
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: u(style.radius), style: .continuous)
            content
                .foregroundStyle(style.primary ? Color.white : Color.ink)
                .background {
                    shape.fill(style.primary ? Color.sea : style.selected ? Color.sea.opacity(0.14) :
                               Color.white.opacity(0.18))
                    shape.fill(Color.white.opacity(focused || hovered ? 0.12 : 0))
                    if style.bordered {
                        shape.strokeBorder(focused ? Color.ink.opacity(0.65) : .white.opacity(0.72), lineWidth: focused ? u(1.8) : 1)
                    }
                }
                .glassFocus(active: focused && style.bordered, shape: shape)
                .contentShape(shape)
                .scaleEffect(reduceMotion ? 1 : pressed ? 0.97 : (focused ? (style.bordered ? 1.025 : 1.04) : 1))
                .shadow(color: .black.opacity(focused ? 0.24 : 0), radius: u(10))
                .opacity(enabled ? 1 : 0.42)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: focused)
                #if os(macOS)
                .onHover { hovered = $0 }
                #endif
        }
    }
}

struct MoreMenu<Content: View>: View {
    var label = "更多"
    @ViewBuilder var content: () -> Content

    private var menu: some View {
        Menu(content: content) {
            Image(systemName: "ellipsis").font(.system(size: u(17), weight: .semibold))
                .frame(width: u(32), height: u(32))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .accessibilityLabel(label)
        .help(label)
    }

    var body: some View {
        menu.buttonStyle(GlassControlStyle())
            .focusEffectDisabled()
    }
}

struct Action: View {
    let title: String
    let icon: String
    var primary = false
    var selected = false
    let perform: () -> Void
    init(_ title: String, _ icon: String, primary: Bool = false, selected: Bool = false, perform: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.primary = primary; self.selected = selected; self.perform = perform
    }
    private var label: some View {
        HStack(spacing: u(8)) {
            Image(systemName: icon)
            if !title.isEmpty { Text(title).lineLimit(1) }
        }.font(.ui(size: u(16), weight: .semibold))
    }

    var body: some View {
        Button(action: perform) {
            label
                .padding(.horizontal, u(title.isEmpty ? 10 : 16))
                .frame(minWidth: u(32), minHeight: u(32))
        }
        .buttonStyle(GlassControlStyle(emphasized: primary || selected))
        .focusEffectDisabled()
    }
}

struct GlassControlStyle: ButtonStyle {
    var emphasized = false
    func makeBody(configuration: Configuration) -> some View {
        Face(label: configuration.label, pressed: configuration.isPressed, emphasized: emphasized)
    }
    private struct Face: View {
        let label: ButtonStyleConfiguration.Label
        let pressed: Bool
        let emphasized: Bool
        @Environment(\.isFocused) private var focused
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var body: some View {
            label
                .foregroundStyle(.white)
                .background(.white.opacity(focused ? 0.20 : emphasized ? 0.10 : 0.01), in: Capsule())
                .controlGlass(in: Capsule())
                .contentShape(Capsule())
                .scaleEffect(reduceMotion ? 1 : pressed ? 0.96 : focused ? 1.06 : 1)
                .shadow(color: .black.opacity(focused ? 0.22 : 0.10), radius: u(8), y: u(4))
                .opacity(enabled ? 1 : 0.42)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
        }
    }
}

struct CollectionCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Face(label: configuration.label, pressed: configuration.isPressed)
    }
    private struct Face: View {
        let label: ButtonStyleConfiguration.Label
        let pressed: Bool
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        var body: some View {
            label
                .contentShape(RoundedRectangle(cornerRadius: u(56)))
                .scaleEffect(reduceMotion ? 1 : pressed ? 0.98 : focused ? 1.035 : 1)
                .shadow(color: .black.opacity(focused ? 0.28 : 0.15), radius: u(focused ? 22 : 12), y: u(12))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
        }
    }
}

private struct ClearControlGlass<S: Shape>: ViewModifier {
    let shape: S
    func body(content: Content) -> some View {
        if #available(tvOS 26, macOS 26, iOS 26, *) {
            content
                .glassEffect(.clear, in: shape)
                .overlay {
                    LinearGradient(stops: [
                        .init(color: .white.opacity(0.10), location: 0),
                        .init(color: .clear, location: 0.23),
                        .init(color: .clear, location: 0.78),
                        .init(color: .white.opacity(0.035), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
        } else {
            content.background(.ultraThinMaterial, in: shape)
        }
    }
}

extension View {
    func controlGlass<S: Shape>(in shape: S) -> some View { modifier(ClearControlGlass(shape: shape)) }
    func collectionGlass() -> some View {
        controlGlass(in: RoundedRectangle(cornerRadius: u(56), style: .continuous))
    }
}

extension View {
    @ViewBuilder func glassFocus<S: Shape>(active: Bool, shape: S) -> some View {
        #if os(tvOS)
        if #available(tvOS 26, *) {
            self.glassEffect(active ? .clear.interactive() : .identity, in: shape)
        } else { self }
        #else
        self
        #endif
    }
}

extension Font {
    static func ui(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        #if os(tvOS)
        let size = max(23, size)
        #endif
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["PREVIEW_FONT"] != nil {
            return .custom("STHeitiSC-Medium", fixedSize: size).weight(weight)
        }
        #endif
        return .system(size: size, weight: weight, design: design)
    }
}
