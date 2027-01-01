import SwiftUI

struct ChannelOptions {
    var folderID: UUID?
    var selectedID: UUID?
    var group: String?
    var query = ""
    var showFilters = false
    var editingStars = false
    var sites = false

    var filtered: Bool { selectedID != nil || group != nil || !query.isEmpty }
}

struct ChannelActions: View {
    let tab: SectionTab
    @Binding var options: ChannelOptions

    var body: some View {
        if options.sites {
            Action("返回频道", "chevron.backward") { options.sites = false }
        } else if options.editingStars {
            Action("完成", "checkmark", primary: true) { options.editingStars = false }
        } else {
            Action("", "magnifyingglass", selected: options.filtered) { options.showFilters = true }
                .accessibilityLabel("搜索与筛选").help("搜索与筛选")
            MoreMenu(label: "更多频道操作") {
                if tab == .starred || options.folderID != nil {
                    Button("管理收藏", systemImage: "star") { options.editingStars = true }
                }
                if tab == .all {
                    Button("官方直播页", systemImage: "arrow.up.right.square") { options.sites = true }
                }
            }
        }
    }
}

struct Browser: View {
    @EnvironmentObject private var store: Store
    let tab: SectionTab
    @Binding var playing: ChannelLineup?
    @Binding var options: ChannelOptions
    let navigation: Namespace.ID
    @State private var lastFolderID: String?
    @FocusState private var folderFocus: String?

    private var available: [Channel] {
        var entries = store.library.channels
        switch tab {
        case .starred: entries = entries.filter { store.library.settings.favorites.contains($0.id) }
        default: break
        }
        if tab == .all, let id = options.folderID { entries = entries.filter { $0.sourceID == id } }
        if let id = options.selectedID { entries = entries.filter { $0.sourceID == id } }
        return entries
    }

    var body: some View {
        let entries = available
        let results = entries.filter { item in
            (options.group == nil || item.group == options.group) &&
            (options.query.isEmpty || item.title.localizedCaseInsensitiveContains(options.query)
                || item.group.localizedCaseInsensitiveContains(options.query))
        }
        let names = Dictionary(uniqueKeysWithValues: store.library.active.map { ($0.id, $0.name) })
        VStack(alignment: .leading, spacing: u(12)) {
            if options.sites {
                OfficialDirectory()
            } else if tab == .all && options.folderID == nil {
                if options.filtered {
                    Action("清除筛选", "xmark") {
                        options.selectedID = nil
                        options.group = nil
                        options.query = ""
                    }
                }
                folders(results)
            } else {
                if tab == .all, let id = options.folderID,
                   let source = store.library.active.first(where: { $0.id == id }) {
                    HStack(spacing: u(16)) {
                        Action("直播", "chevron.backward") { closeFolder() }
                        Text(source.name).font(.ui(size: u(23), weight: .semibold))
                        Text("\(results.count) 个频道").font(.ui(size: u(16))).foregroundStyle(Color.muted)
                        Spacer()
                    }
                }
                if options.editingStars {
                    Text("选择频道即可添加或取消收藏").font(.ui(size: u(16))).foregroundStyle(Color.sea)
                } else if options.filtered {
                    let description = [options.selectedID.flatMap { names[$0] }, options.group, options.query]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    Action(String(description.prefix(32)), "xmark", selected: true) {
                        options.selectedID = nil
                        options.group = nil
                        options.query = ""
                    }.accessibilityLabel("清除筛选，\(description)")
                }
                if results.isEmpty {
                    Text(emptyMessage).font(.ui(size: u(18))).foregroundStyle(Color.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    grid(results, names: names)
                }
            }
        }
        #if os(tvOS)
        .onExitCommand(perform: options.folderID != nil || options.sites || options.editingStars || options.filtered ? dismissMode : nil)
        #endif
        .onChange(of: store.library.active) { _, active in
            if let id = options.folderID, !active.contains(where: { $0.id == id }) { closeFolder() }
            if let id = options.selectedID, !active.contains(where: { $0.id == id }) {
                options.selectedID = nil
                options.group = nil
            }
        }
        .sheet(isPresented: $options.showFilters) {
            FilterPanel(sources: store.library.active, groups: Set(entries.map(\.group)).sorted(),
                        selectedID: $options.selectedID, group: $options.group, query: $options.query)
        }
    }

    private func dismissMode() {
        if options.sites { options.sites = false }
        else if options.editingStars { options.editingStars = false }
        else if options.filtered {
            options.selectedID = nil
            options.group = nil
            options.query = ""
        } else { closeFolder() }
    }

    private func closeFolder() {
        let previous = options.folderID
        options.folderID = nil
        options.editingStars = false
        if let previous { lastFolderID = previous.uuidString; folderFocus = previous.uuidString }
    }

    private func folders(_ results: [Channel]) -> some View {
        let sources = store.library.liveCollections.filter { source in
            if let id = options.selectedID, !source.sourceIDs.contains(id) { return false }
            return !options.filtered || results.contains(where: { source.sourceIDs.contains($0.sourceID) })
                || (options.group == nil && source.name.localizedCaseInsensitiveContains(options.query))
        }
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: u(330), maximum: u(420)), spacing: u(30))],
                      alignment: .leading, spacing: u(30)) {
                ForEach(sources) { source in
                    collectionPanel(source, first: sources.first?.id)
                }
            }
            .padding(.vertical, u(15)).padding(.horizontal, u(8))
            if sources.isEmpty {
                Text("没有符合条件的订阅源").font(.ui(size: u(18))).foregroundStyle(Color.muted)
                    .padding(u(24))
            }
        }
        #if os(tvOS)
        .scrollClipDisabled()
        #endif
    }

    private func collectionChannels(_ source: LiveCollection) -> [Channel] {
        let query = source.name.localizedCaseInsensitiveContains(options.query) ? "" : options.query
        return source.channels.filter { channel in
            (options.selectedID == nil || channel.sourceID == options.selectedID) &&
            (options.group == nil || channel.group == options.group) &&
            (query.isEmpty || channel.title.localizedCaseInsensitiveContains(query)
                || channel.group.localizedCaseInsensitiveContains(query))
        }
    }

    private func startCollection(_ source: LiveCollection) {
        let channels = collectionChannels(source)
        guard let first = channels.first else {
            store.alert = "该订阅没有可播放频道，请在订阅源中刷新，或调整筛选条件。"
            return
        }
        lastFolderID = source.id
        playing = ChannelLineup(channels, selected: first)
    }

    private func collectionPanel(_ source: LiveCollection, first: String?) -> some View {
        let channels = collectionChannels(source)
        return Button { startCollection(source) } label: {
            HStack(spacing: u(23)) {
                Image(systemName: "tv")
                    .symbolRenderingMode(.hierarchical)
                    .font(.ui(size: u(34), weight: .medium))
                    .foregroundStyle(Color.ink)
                    .frame(width: u(78), height: u(78))
                    .background(.white.opacity(0.32), in: RoundedRectangle(cornerRadius: u(28), style: .continuous))
                    .shadow(color: .black.opacity(0.14), radius: u(8), y: u(4))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: u(10)) {
                    Text(source.name).font(.ui(size: u(24), weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text("\(channels.count) 个频道")
                        .font(.ui(size: u(17))).foregroundStyle(.white.opacity(0.78))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(u(28))
            .frame(minHeight: u(144))
            .background(.white.opacity(0.01), in: RoundedRectangle(cornerRadius: u(56), style: .continuous))
            .collectionGlass()
        }
        .buttonStyle(CollectionCardStyle())
        .focusEffectDisabled()
        .focused($folderFocus, equals: source.id)
        #if os(tvOS)
        .prefersDefaultFocus(source.id == (lastFolderID ?? first), in: navigation)
        #endif
        .accessibilityLabel(source.name + "，\(channels.count) 个频道")
        .accessibilityHint("直接播放，方向键切换频道")
        .accessibilityIdentifier("source-folder-" + source.id)
    }

    private func grid(_ results: [Channel], names: [UUID: String]) -> some View {
        // Show the source only where users need to distinguish matching names.
        let counts = results.reduce(into: [String: Int]()) { $0[$1.title, default: 0] += 1 }
        let central = false
        #if os(tvOS)
        // Keep the TV safe area intact. The focus engine can lift cards into the gutters.
        let gutter: CGFloat = 40
        let rowGap: CGFloat = central ? 100 : 40
        #else
        let gutter: CGFloat = 18
        let rowGap: CGFloat = central ? 24 : 16
        #endif
        let columns = Array(repeating: GridItem(.flexible(), spacing: gutter), count: central ? 6 : 5)
        return GeometryReader { area in
            let rows: CGFloat = central ? 3 : 5
            let available = (area.size.height - u(14) - rowGap * (rows - 1)) / rows
            let height = min(max(available.rounded(.down), u(central ? 102 : 62)), u(central ? 165 : 96))
            ScrollView {
                LazyVGrid(columns: columns, spacing: rowGap) {
                    channelCards(results, lineup: results, names: names,
                                 counts: counts, central: central, height: height)
                }
                .padding(.vertical, u(7))
            }
            #if os(tvOS)
            .scrollClipDisabled()
            #endif
        }
        .id("\(options.query)-\(options.selectedID?.uuidString ?? "")-\(options.group ?? "")")
    }

    private func channelCards(_ channels: [Channel], lineup: [Channel], names: [UUID: String],
                              counts: [String: Int], central: Bool, height: CGFloat) -> some View {
        ForEach(channels) { item in
            let saved = store.library.settings.favorites.contains(item.id)
            let source = counts[item.title] == 1 ? nil : names[item.sourceID]
            Button {
                if options.editingStars { store.star(item) }
                else { playing = ChannelLineup(lineup, selected: item) }
            } label: {
                ChannelTile(channel: item, source: source, saved: saved,
                            editing: options.editingStars, central: central, height: height)
            }
            #if os(tvOS)
            .buttonStyle(.card)
            .buttonBorderShape(.roundedRectangle(radius: u(17)))
            .prefersDefaultFocus(item.id == lineup.first?.id, in: navigation)
            .onPlayPauseCommand {
                if !options.editingStars { playing = ChannelLineup(lineup, selected: item) }
            }
            #else
            .buttonStyle(TileStyle(selected: options.editingStars && saved, radius: 17))
            #endif
            .accessibilityLabel([item.title, source, saved ? "已收藏" : nil].compactMap { $0 }.joined(separator: "，"))
            .accessibilityHint(options.editingStars ? (saved ? "取消收藏" : "添加到收藏") : "播放频道")
            #if os(macOS)
            .help([item.title, names[item.sourceID], item.group].compactMap { $0 }.joined(separator: " · "))
            #endif
            .contextMenu {
                Button(saved ? "取消收藏" : "添加到收藏",
                       systemImage: saved ? "star.slash" : "star") { store.star(item) }
            }
        }
    }

    private var emptyMessage: String {
        if options.filtered { return "没有符合条件的频道" }
        if tab == .starred { return "在「直播」中长按频道或打开「…」管理收藏。" }
        if !store.busy.isEmpty { return "正在读取频道…" }
        return "请在「订阅源」中启用或刷新订阅。"
    }
}

struct ChannelTile: View {
    let channel: Channel
    let source: String?
    let saved: Bool
    let editing: Bool
    let central: Bool
    let height: CGFloat

    #if os(tvOS)
    @Environment(\.isFocused) private var focused
    #else
    private var focused: Bool { false }
    #endif

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: u(17), style: .continuous)
        let parts = channel.title.split(separator: " ", maxSplits: 1)
        let numbered = channel.title.hasPrefix("CCTV-") && parts.count == 2
        ZStack(alignment: central ? .bottomLeading : .leading) {
            Color(rgb: 0x54565C)
            ChannelStill(channel: channel)
            LinearGradient(stops: [
                .init(color: .black.opacity(0.85), location: 0),
                .init(color: .black.opacity(0.63), location: 0.38),
                .init(color: .clear, location: 1)
            ], startPoint: central ? .bottom : .leading, endPoint: central ? .top : .trailing)
            VStack(alignment: .leading, spacing: u(2)) {
                if numbered {
                    Text(parts[0])
                        .font(.system(size: u(central ? 23 : 20), weight: .bold, design: .rounded))
                    Text(parts[1]).font(.ui(size: u(16), weight: .medium))
                } else {
                    HStack(spacing: u(7)) {
                        if let logo = channel.logo {
                            AsyncImage(url: logo) { phase in
                                phase.image?.resizable().scaledToFit().frame(width: u(28), height: u(22))
                            }
                        }
                        Text(channel.title).font(.ui(size: u(19), weight: .semibold)).lineLimit(2)
                    }
                }
                if let source {
                    Text(source).font(.ui(size: u(14))).foregroundStyle(.white.opacity(0.88))
                }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .shadow(color: .black.opacity(0.65), radius: u(2), y: u(1))
            .padding(.horizontal, u(13)).padding(.vertical, u(central ? 12 : 4))
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .foregroundStyle(.white)
        .clipShape(shape)
        .overlay(alignment: .topTrailing) {
            if saved || editing {
                Image(systemName: saved ? "star.fill" : "star")
                    .font(.system(size: u(14)))
                    .foregroundStyle(saved ? Color.yellow : .white)
                    .padding(u(5)).background(.black.opacity(0.65), in: Circle())
                    .padding(u(7))
            }
        }
        .overlay(shape.strokeBorder(.white.opacity(focused ? 1 : 0.15), lineWidth: focused ? u(3) : 1))
    }
}

struct FilterPanel: View {
    @Environment(\.dismiss) var dismiss
    let sources: [Subscription]
    let groups: [String]
    @Binding var selectedID: UUID?
    @Binding var group: String?
    @Binding var query: String
    var body: some View {
        VStack(alignment: .leading, spacing: u(18)) {
            HStack {
                Text("搜索与筛选").font(.ui(size: u(24), weight: .bold))
                Spacer()
                Action("重置", "arrow.counterclockwise") { selectedID = nil; group = nil; query = "" }
                Action("完成", "checkmark", primary: true) { dismiss() }
            }
            TextField("搜索频道或分组", text: $query).entryStyle().onSubmit { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: u(14)) {
                    Text("订阅源").foregroundStyle(Color.muted)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: u(155)), spacing: u(10))], spacing: u(10)) {
                        choice("全部来源", selectedID == nil) { selectedID = nil; group = nil }
                        ForEach(sources) { item in
                            choice(item.name, item.id == selectedID) { selectedID = item.id; group = nil }
                        }
                    }
                    Text("频道分组").foregroundStyle(Color.muted).padding(.top, u(8))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: u(155)), spacing: u(10))], spacing: u(10)) {
                        choice("全部分组", group == nil) { group = nil }
                        ForEach(groups, id: \.self) { title in
                            choice(title, group == title) { group = title }
                        }
                    }
                }.padding(u(6))
            }
        }.font(.ui(size: u(16))).padding(u(32)).frame(width: u(750), height: u(510)).background(Backdrop())
    }
    private func choice(_ name: String, _ selected: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(name).lineLimit(1).frame(maxWidth: .infinity).frame(height: u(44)).padding(.horizontal, u(8))
        }.buttonStyle(TileStyle(selected: selected))
    }
}
