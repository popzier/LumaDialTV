import SwiftUI

@main
struct LumaDialTV: App {
    @StateObject private var store = Store()
    #if targetEnvironment(simulator)
    init() {
        if let font = ProcessInfo.processInfo.environment["PREVIEW_FONT"] {
            CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: font) as CFURL, .process, nil)
        }
    }
    #endif
    var body: some Scene {
        #if os(macOS)
        Window("LumaDial TV", id: "main") {
            Home().environmentObject(store)
                .frame(minWidth: 940, minHeight: 620)
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 1160, height: 740)
        #else
        WindowGroup {
            #if os(iOS)
            GeometryReader { geo in
                Home().environmentObject(store)
                    .frame(width: 1200, height: 675)
                    .scaleEffect(min(geo.size.width / 1200, geo.size.height / 675))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }.background(Color.night).ignoresSafeArea()
            .statusBarHidden()
            .onAppear {
                let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
                scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
            }
            #else
            Home().environmentObject(store)
            #endif
        }
        #endif
    }
}

struct EditorItem: Identifiable {
    var source: Subscription?
    var id: String { source?.id.uuidString ?? "new" }
}

struct Home: View {
    @EnvironmentObject private var store: Store
    @StateObject private var bili = BiliModel()
    @Namespace private var navigation
    #if targetEnvironment(simulator)
    @State private var tab: SectionTab = .all
    #else
    @State private var tab = SectionTab.all
    #endif
    @State private var options = ChannelOptions()
    @State private var editor: EditorItem?
    @State private var playing: ChannelLineup?
    #if os(macOS)
    @State private var sharing = false
    #endif

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 0) {
                header
                    #if os(tvOS)
                    .focusSection()
                    #endif
                    .padding(.bottom, u(31))
                Group {
                    if tab == .bilibili {
                        BiliScreen(model: bili)
                    } else if tab == .sources {
                        Sources(editor: $editor)
                    } else if tab == .all && store.library.settings.sources.isEmpty && !options.sites {
                        welcome
                    } else {
                        Browser(tab: tab, playing: $playing, options: $options, navigation: navigation).id(tab)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                #if os(tvOS)
                // Extend the content's focus guide across the full page, even
                // when a single collection sits to the left of the tab bar.
                .focusSection()
                #endif
            }
            #if os(tvOS)
            .focusScope(navigation)
            .disabled(editor != nil)
            .accessibilityHidden(editor != nil)
            #elseif os(macOS)
            .padding(.horizontal, 38).padding(.top, 28).padding(.bottom, 20)
            #elseif os(iOS)
            .padding(.horizontal, 52).padding(.vertical, 32)
            #endif
            #if os(tvOS)
            if let item = editor {
                Color.black.opacity(0.32).ignoresSafeArea()
                    .accessibilityHidden(true)
                Editor(existing: item.source, cancel: { editor = nil }) {
                    editor = nil
                    if item.source == nil { tab = .all }
                }
                .id(item.id)
                .environment(\.isEnabled, true)
                .zIndex(1)
            }
            #endif
            #if os(macOS)
            if let playing {
                PlayerScreen(lineup: playing, close: { self.playing = nil })
            }
            #endif
        }
        .foregroundStyle(Color.ink)
        .preferredColorScheme(.light)
        .tint(.sea)
        .onChange(of: tab) { _, _ in options = ChannelOptions() }
        .task { await store.refreshAll(staleOnly: true) }
        #if !os(tvOS)
        .sheet(item: $editor) { item in
            Editor(existing: item.source) {
                editor = nil
                if item.source == nil { tab = .all }
            }
        }
        #endif
        #if !os(macOS)
        .fullScreenCover(item: $playing) { item in
            PlayerScreen(lineup: item, close: { playing = nil })
        }
        #else
        .sheet(isPresented: $sharing) { SharePanel(share: store.share) }
        #endif
        .alert("提示", isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } })) {
            Button("好") { store.alert = nil }
        } message: { Text(store.alert ?? "") }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0).frame(maxWidth: .infinity)
            GlassTabs(tab: $tab).layoutPriority(2)
            HStack(spacing: u(11)) {
                if !store.busy.isEmpty { ProgressView().controlSize(.small) }
                #if os(macOS)
                let shareTitle = store.share.address == nil ? "分享给 APTV" : "正在分享"
                Action("", "airplayvideo", selected: store.share.address != nil) { sharing = true }
                    .accessibilityLabel(shareTitle).help(shareTitle)
                #endif
                if tab == .sources {
                    SourceActions(editor: $editor)
                } else if tab != .bilibili && !store.library.settings.sources.isEmpty {
                    ChannelActions(tab: tab, options: $options)
                }
            }.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var welcome: some View {
        HStack(spacing: u(50)) {
            VStack(alignment: .leading, spacing: 0) {
                Label("多源播放器", systemImage: "waveform").foregroundStyle(Color.sea)
                    .font(.ui(size: u(17), weight: .semibold))
                Text("添加第一个订阅").font(.ui(size: u(43), weight: .bold))
                    .padding(.top, u(14)).padding(.bottom, u(16))
                Text("粘贴 M3U 或 M3U8 链接。\n多个订阅的频道会一起显示，也可以按来源切换。")
                    .font(.ui(size: u(17))).foregroundStyle(Color.muted).lineSpacing(u(6)).fixedSize(horizontal: false, vertical: true)
                GlassGroup {
                    HStack(spacing: u(14)) {
                        Action("添加订阅", "plus", primary: true) { editor = EditorItem() }
                        Action("官方直播页", "tv") { options.sites = true }
                    }
                }.padding(.top, u(32))
            }.frame(minWidth: u(350), maxWidth: .infinity, alignment: .leading)
            Artwork().frame(maxWidth: u(425)).offset(y: u(18))
        }.padding(.horizontal, u(52))
    }
}
