import SwiftUI
import Security
import CoreImage.CIFilterBuiltins
import AVKit

private enum BiliVault {
    static let service = (Bundle.main.bundleIdentifier ?? "LumaDialTV") + ".bilibili"
    static let account = "web-session"
    static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    static func restore(into api: BiliAPI) {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let rows = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]] else { return }
        for row in rows {
            let properties = Dictionary(uniqueKeysWithValues: row.map { (HTTPCookiePropertyKey($0.key), $0.value) })
            if let cookie = HTTPCookie(properties: properties), permitted(cookie),
               cookie.expiresDate.map({ $0 > Date() }) ?? true {
                api.session.configuration.httpCookieStorage?.setCookie(cookie)
            }
        }
    }
    static func permitted(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return domain == "bilibili.com" || domain.hasSuffix(".bilibili.com")
    }
    static func save(_ api: BiliAPI) throws {
        let rows = (api.session.configuration.httpCookieStorage?.cookies ?? []).filter(permitted).compactMap { cookie -> [String: Any]? in
            guard let properties = cookie.properties else { return nil }
            return Dictionary(uniqueKeysWithValues: properties.map { ($0.key.rawValue, $0.value) })
        }
        guard !rows.isEmpty else { throw BiliError.service(-101, "未收到登录凭证") }
        let data = try PropertyListSerialization.data(fromPropertyList: rows, format: .binary, options: 0)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var request = query
            request[kSecValueData as String] = data
            request[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else { throw SourceError.storage }
        } else if status != errSecSuccess { throw SourceError.storage }
    }
    static func clear() { SecItemDelete(query as CFDictionary) }
}

@MainActor
final class BiliModel: ObservableObject {
    let api: BiliAPI
    init(api: BiliAPI = BiliAPI()) { self.api = api }
    @Published var user: BiliUser?
    @Published var rooms: [BiliRoom] = []
    @Published var error: String?
    @Published var loading = false
    @Published var qr: BiliQR?
    @Published var loginMessage = "正在获取二维码…"
    @Published var loginFinished = false
    @Published var loginExpired = false
    private var restored = false

    func restore() async {
        guard !restored else { return }
        restored = true
        BiliVault.restore(into: api)
        guard !(api.session.configuration.httpCookieStorage?.cookies ?? []).isEmpty else { return }
        do { user = try await api.user() }
        catch is CancellationError { return }
        catch let failure as BiliError {
            if case .service(-101, _) = failure { logout() }
            else { error = failure.localizedDescription }
        } catch { self.error = "无法验证已保存的登录状态，请重试。" }
    }
    func login() async {
        qr = nil; loginExpired = false; loginFinished = false; loginMessage = "正在获取二维码…"
        do {
            let code = try await api.qr()
            try Task.checkCancellation()
            guard code.url.scheme == "https", ["passport.bilibili.com", "account.bilibili.com"].contains(code.url.host ?? "") else { throw BiliError.invalidResponse }
            qr = code
            loginMessage = "使用哔哩哔哩手机客户端扫码"
            for _ in 0..<90 {
                try await Task.sleep(for: .seconds(2))
                let result = try await api.poll(code.qrcode_key)
                try Task.checkCancellation()
                switch result.state {
                case .waiting: break
                case .scanned: loginMessage = "已扫码，请在手机上确认登录"
                case .expired: loginExpired = true; qr = nil; loginMessage = "二维码已过期，请刷新"; return
                case .failed: throw BiliError.service(result.code, result.message)
                case .confirmed:
                    let account = try await api.user()
                    try Task.checkCancellation()
                    guard account.isLogin else { throw BiliError.service(-101, "登录未完成") }
                    try BiliVault.save(api)
                    user = account; qr = nil; loginFinished = true; loginMessage = "登录成功"
                    return
                }
            }
            loginExpired = true; qr = nil; loginMessage = "二维码已过期，请刷新"
        } catch {
            guard !Task.isCancelled else { return }
            qr = nil; loginExpired = true; loginMessage = error.localizedDescription
        }
    }
    func load(following: Bool) async {
        loading = true; error = nil
        defer { loading = false }
        do {
            let list = try await (following ? api.following() : api.recommendations())
            try Task.checkCancellation()
            rooms = list
        } catch {
            guard !Task.isCancelled else { return }
            if let failure = error as? BiliError, case .service(-101, _) = failure { logout() }
            rooms = []; self.error = error.localizedDescription
        }
    }
    func logout() {
        api.clearCookies(); BiliVault.clear(); user = nil; rooms = []; loginFinished = false; qr = nil
    }
}

struct BiliContentModePicker: View {
    @Binding var showingVideos: Bool

    var body: some View {
        Picker("内容类型", selection: $showingVideos) {
            Text("直播").tag(false)
            Text("视频").tag(true)
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: u(230))
        .accessibilityIdentifier("bili-content-mode")
    }
}

struct BiliScreen: View {
    @ObservedObject var model: BiliModel
    @State private var showingVideos = false
    @State private var loggingIn = false
    @State private var loginAttempt = 0
    @State private var following = false
    @State private var address = ""
    @State private var selected: BiliRoom?
    @State private var resolving = false
    @State private var confirmLogout = false
    @State private var roomError: String?
    @State private var requestedRoom: Int64?
    @State private var liveSearch: LiveSearchRequest?
    @State private var liveResults: [BiliRoom] = []
    @State private var liveSearchLoading = false
    @State private var liveSearchError: String?
    @State private var livePages = 0
    @State private var liveTotal = 0
    private struct LiveSearchRequest: Hashable {
        let keyword: String
        var page = 1
        let nonce = UUID()
    }
    private var displayedRooms: [BiliRoom] { liveSearch == nil ? model.rooms : liveResults }
    private var roomListLoading: Bool { liveSearch == nil ? model.loading : liveSearchLoading }
    private var roomListError: String? { liveSearch == nil ? model.error : liveSearchError }

    var body: some View {
        VStack(alignment: .leading, spacing: u(20)) {
            if loggingIn {
                loginPanel
            } else {
                HStack(spacing: u(16)) {
                    Text("哔哩哔哩").font(.ui(size: u(27), weight: .semibold))
                    if let user = model.user {
                        Text(ProcessInfo.processInfo.arguments.contains("--redact-account") ? "账号已隐藏" : user.uname)
                            .font(.ui(size: u(17))).lineLimit(1)
                        Action("退出登录", "rectangle.portrait.and.arrow.right") { confirmLogout = true }
                    } else {
                        Action("扫码登录", "qrcode", primary: true) { loggingIn = true }
                            .accessibilityIdentifier("bili-login")
                    }
                    Spacer()
                }
                #if os(tvOS)
                .focusSection()
                #endif
                if showingVideos {
                    BiliVideoBrowser(api: model.api, showingVideos: $showingVideos)
                } else {
                    HStack(spacing: u(30)) {
                        #if os(tvOS)
                        TVGlassEntry(title: "搜索直播", placeholder: "搜索直播、主播，或输入房间号 / 链接", text: $address, initiallyFocused: true, onSubmit: openRoom)
                            .disabled(resolving)
                        #else
                        TextField("搜索直播、主播，或输入房间号 / 链接", text: $address).textFieldStyle(.roundedBorder)
                            .onSubmit { openRoom() }.disabled(resolving)
                        #endif
                        if resolving {
                            ProgressView("正在查找…").tint(.white)
                        }
                        BiliContentModePicker(showingVideos: $showingVideos)
                    }
                    #if os(tvOS)
                    .focusSection()
                    #endif
                    HStack(spacing: u(16)) {
                        Action("推荐直播", "dot.radiowaves.left.and.right", selected: !following && liveSearch == nil) { clearLiveSearch(); following = false }
                        Action("关注中的直播", "heart", selected: following && liveSearch == nil) { clearLiveSearch(); following = true }
                            .disabled(model.user == nil)
                        Spacer()
                        if roomListLoading { ProgressView().tint(.white) }
                        Action("刷新", "arrow.clockwise") {
                            if let liveSearch { self.liveSearch = LiveSearchRequest(keyword: liveSearch.keyword, page: liveSearch.page) }
                            else { Task { await model.load(following: following) } }
                        }.disabled(roomListLoading)
                    }
                    if let liveSearch {
                        HStack(spacing: u(14)) {
                            Text("\(liveTotal) 个直播 · 第 \(liveSearch.page) / \(max(1, livePages)) 页")
                                .font(.ui(size: u(16))).accessibilityIdentifier("bili-live-search-summary")
                            Spacer()
                            Action("上一页", "chevron.left") { self.liveSearch = LiveSearchRequest(keyword: liveSearch.keyword, page: liveSearch.page - 1) }
                                .disabled(roomListLoading || liveSearch.page <= 1)
                            Action("下一页", "chevron.right") { self.liveSearch = LiveSearchRequest(keyword: liveSearch.keyword, page: liveSearch.page + 1) }
                                .disabled(roomListLoading || liveSearch.page >= livePages)
                        }
                    }
                    if let error = roomError ?? roomListError {
                        Text(error).font(.ui(size: u(16))).foregroundStyle(.white.opacity(0.85))
                            .accessibilityIdentifier("bili-error")
                    }
                    if displayedRooms.isEmpty && !roomListLoading && roomListError == nil {
                        Text(liveSearch != nil ? "没有找到正在直播的相关房间，换个关键词试试。" : (following ? "关注的主播暂未开播" : "暂无推荐直播，可搜索关键词或输入房间号观看"))
                            .font(.ui(size: u(18))).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: u(280)), spacing: u(22))], spacing: u(22)) {
                                ForEach(displayedRooms) { room in
                                    Button { selected = room } label: {
                                        VStack(alignment: .leading, spacing: u(12)) {
                                            Label(room.owner, systemImage: "dot.radiowaves.left.and.right")
                                                .font(.ui(size: u(16))).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                                            Text(room.title).font(.ui(size: u(21), weight: .semibold)).lineLimit(2)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }.padding(u(25)).frame(height: u(130))
                                        .controlGlass(in: RoundedRectangle(cornerRadius: u(38), style: .continuous))
                                    }.buttonStyle(CollectionCardStyle()).focusEffectDisabled()
                                    .accessibilityIdentifier("bili-room-\(room.id)")
                                }
                            }.padding(u(10))
                        }
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .task(id: following) {
            await model.restore()
            await model.load(following: following)
        }
        .task(id: liveSearch) {
            guard let request = liveSearch else { return }
            liveSearchLoading = true; liveSearchError = nil; liveResults = []; livePages = 0; liveTotal = 0
            do {
                let response = try await model.api.searchLiveRooms(request.keyword, page: request.page)
                try Task.checkCancellation()
                var seen = Set<Int64>()
                liveResults = response.result.filter { $0.live && seen.insert($0.id).inserted }
                livePages = response.numPages; liveTotal = response.numResults
                liveSearchLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                liveSearchLoading = false; liveSearchError = error.localizedDescription
            }
        }
        .task(id: requestedRoom) {
            guard let id = requestedRoom else { return }
            resolving = true
            defer { resolving = false; requestedRoom = nil }
            do {
                let room = try await model.api.room(id)
                try Task.checkCancellation()
                guard room.live else { throw BiliError.offline }
                selected = room
            } catch { if !Task.isCancelled { roomError = error.localizedDescription } }
        }
        .onChange(of: model.loginFinished) { _, done in
            if done { loggingIn = false; following = true }
        }
        .onChange(of: model.user?.mid) { _, id in
            if id == nil { following = false }
        }
        .confirmationDialog("退出哔哩哔哩登录？", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                model.logout()
                if following { following = false }
                else { Task { await model.load(following: false) } }
            }
        }
        #if os(macOS)
        .sheet(item: $selected) { room in BiliLivePlayer(room: room, api: model.api) { selected = nil } }
        #else
        .fullScreenCover(item: $selected) { room in BiliLivePlayer(room: room, api: model.api) { selected = nil } }
        #endif
        #if os(tvOS)
        .onExitCommand(perform: loggingIn ? { loggingIn = false } : nil)
        #endif
    }

    private var loginPanel: some View {
        VStack(spacing: u(20)) {
            Text("扫码登录哔哩哔哩").font(.ui(size: u(29), weight: .semibold))
            Group {
                if let qr = model.qr, let code = qrImage(qr.url) {
                    Image(decorative: code, scale: 1).resizable().interpolation(.none)
                        .frame(width: u(220), height: u(220)).padding(u(20))
                        .background(.white, in: RoundedRectangle(cornerRadius: u(24)))
                        .accessibilityLabel("哔哩哔哩登录二维码")
                        .accessibilityIdentifier("bili-qr")
                } else if model.loginExpired {
                    Image(systemName: "qrcode").font(.ui(size: u(80))).frame(height: u(220))
                } else { ProgressView().tint(.white).frame(height: u(220)) }
            }
            Text(model.loginMessage).font(.ui(size: u(18))).accessibilityIdentifier("bili-login-status")
            HStack(spacing: u(20)) {
                Action("返回", "chevron.backward") { loggingIn = false }
                Action("刷新二维码", "arrow.clockwise") { loginAttempt += 1 }
            }
        }
        .padding(u(32)).frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: loginAttempt) { await model.login() }
    }
    private func qrImage(_ url: URL) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
    private func openRoom() {
        guard !resolving, !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        roomError = nil
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = try? BiliRoom.number(from: text) {
            requestedRoom = id
        } else if text.lowercased().hasPrefix("http://") || text.lowercased().hasPrefix("https://") {
            roomError = BiliError.invalidRoom.localizedDescription
        } else {
            liveSearch = LiveSearchRequest(keyword: String(text.prefix(100)))
        }
    }
    private func clearLiveSearch() {
        liveSearch = nil; liveResults = []; liveSearchLoading = false; liveSearchError = nil; roomError = nil
    }
}

struct BiliLivePlayer: View {
    let room: BiliRoom
    let api: BiliAPI
    let close: () -> Void
    @State private var player = AVPlayer()
    @State private var error: String?
    @State private var ready = false
    @State private var paused = false
    @State private var attempt = 0
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            BiliNativePlayer(player: player).ignoresSafeArea().allowsHitTesting(false)
            #if os(tvOS)
            Color.clear.contentShape(Rectangle()).focusable(ready).focusEffectDisabled()
                .accessibilityLabel("直播画面")
                .accessibilityValue(paused ? "已暂停" : "正在播放")
                .accessibilityHint("播放暂停键控制播放，返回键退出")
            #endif
            if ready && paused {
                Image(systemName: "pause.fill").font(.ui(size: u(34)))
                    .padding(u(24)).background(.ultraThinMaterial, in: Circle())
                    .allowsHitTesting(false)
            }
            if !ready {
                VStack(spacing: u(22)) {
                    Text(room.title).font(.ui(size: u(27), weight: .semibold))
                    if let error {
                        Text(error).font(.ui(size: u(18)))
                        Action("重试", "arrow.clockwise") { attempt += 1 }
                    } else {
                        ProgressView().tint(.white)
                        Text("正在连接直播…").font(.ui(size: u(18)))
                    }
                    Action("返回", "chevron.backward", perform: close)
                }.padding(u(30))
            }
            #if os(macOS) || os(iOS)
            if ready {
                VStack { HStack { Action("返回", "chevron.backward", perform: close); Spacer() }; Spacer() }.padding(u(20))
            }
            #endif
        }
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        .task(id: attempt) {
            ready = false; error = nil
            player.pause(); player.replaceCurrentItem(with: nil)
            do {
                let url = try await api.stream(room.id)
                try Task.checkCancellation()
                let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": ["Referer": "https://live.bilibili.com/"]])
                let item = AVPlayerItem(asset: asset)
                player.replaceCurrentItem(with: item)
                let success = await Playback.start(player, item: item)
                guard !Task.isCancelled else { return }
                guard success else { player.pause(); throw BiliError.service(-1, "直播连接失败，请重试") }
                ready = true
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification)) { event in
            guard let item = event.object as? AVPlayerItem, item === player.currentItem else { return }
            player.pause(); ready = false; error = "直播已断开，请重试。"
        }
        .onReceive(player.publisher(for: \.timeControlStatus).receive(on: RunLoop.main)) { status in
            paused = status == .paused
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { event in
            guard let item = event.object as? AVPlayerItem, item === player.currentItem else { return }
            player.pause(); ready = false; error = "直播已结束。"
        }
        .onDisappear { player.pause(); player.replaceCurrentItem(with: nil) }
        #if os(tvOS)
        .onPlayPauseCommand { if player.rate == 0 { player.play() } else { player.pause() } }
        .onExitCommand(perform: close)
        #endif
    }
}

#if os(macOS)
private struct BiliNativePlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView(); view.controlsStyle = .none; view.player = player; return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) { view.player = player }
}
#else
private struct BiliNativePlayer: UIViewControllerRepresentable {
    let player: AVPlayer
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let view = AVPlayerViewController(); view.player = player; view.showsPlaybackControls = false
        return view
    }
    func updateUIViewController(_ view: AVPlayerViewController, context: Context) { view.player = player }
}
#endif
