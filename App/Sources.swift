import SwiftUI

struct SourceActions: View {
    @EnvironmentObject private var store: Store
    @Binding var editor: EditorItem?

    var body: some View {
        let canRefresh = store.library.settings.sources.contains { $0.testList == nil }
        if canRefresh || !store.missingTestLists.isEmpty {
            MoreMenu(label: "更多订阅操作") {
                if canRefresh {
                    Button("全部刷新", systemImage: "arrow.clockwise") { Task { await store.refreshAll() } }
                        .disabled(!store.busy.isEmpty || !store.library.active.contains { $0.testList == nil })
                }
                if !store.missingTestLists.isEmpty {
                    Button("恢复测试源", systemImage: "arrow.uturn.backward") { store.restoreTestLists() }
                }
            }
        }
        Action("添加订阅", "plus", primary: true) { editor = EditorItem() }
    }
}

struct Sources: View {
    @EnvironmentObject var store: Store
    @Binding var editor: EditorItem?
    @State private var removing: Subscription?
    var body: some View {
        let sources = store.library.settings.sources
        VStack(alignment: .leading, spacing: u(16)) {
            if sources.isEmpty {
                VStack(spacing: u(14)) {
                    Image(systemName: "square.stack.3d.up").font(.ui(size: u(42))).foregroundStyle(Color.sea)
                    Text("还没有订阅源").font(.ui(size: u(22), weight: .bold))
                    Text("每个订阅都可以单独更新、暂停或移除。").font(.ui(size: u(16))).foregroundStyle(Color.muted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: u(14)) {
                        ForEach(sources) { source in row(source) }
                    }.padding(u(5))
                }
            }
        }
        .alert("移除「\(removing?.name ?? "")」？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { source in
            Button("移除", role: .destructive) { store.remove(source) }
            Button("取消", role: .cancel) {}
        } message: { _ in Text("同时移除该来源的频道和收藏。其他订阅不受影响。") }
    }
    private func row(_ source: Subscription) -> some View {
        let snapshot = store.library.snapshots[source.id]
        let busy = store.busy.contains(source.id)
        return HStack(spacing: u(16)) {
            VStack(alignment: .leading, spacing: u(6)) {
                HStack {
                    Text(source.name).font(.ui(size: u(19), weight: .semibold)).lineLimit(1)
                    if busy { ProgressView().controlSize(.small) }
                }
                HStack(spacing: u(12)) {
                    if let host = source.url.host, source.testList == nil {
                        Text(host).lineLimit(1).truncationMode(.middle)
                    }
                    Text("\(snapshot?.channels.count ?? 0) 个频道").fixedSize()
                    if let snapshot, source.testList == nil {
                        Text(snapshot.updated, format: .dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
                            .fixedSize()
                    }
                }.foregroundStyle(Color.muted).font(.ui(size: u(14)))
                if let issue = store.errors[source.id], source.enabled {
                    Text(issue + (snapshot == nil ? "" : " 已保留上次列表。"))
                        .font(.ui(size: u(14))).foregroundStyle(Color.warning)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if #available(tvOS 18, *) {
                Toggle("启用\(source.name)", isOn: Binding(
                    get: { source.enabled },
                    set: { if $0 != source.enabled { store.toggle(source.id) } }
                ))
                .labelsHidden().toggleStyle(.switch).disabled(busy)
            } else {
                Action(source.enabled ? "停用" : "启用", source.enabled ? "pause" : "play") {
                    store.toggle(source.id)
                }.disabled(busy)
            }
            MoreMenu(label: "\(source.name)的更多操作") {
                if source.testList == nil {
                    Button("刷新", systemImage: "arrow.clockwise") { Task { await store.refresh(source.id) } }
                        .disabled(!source.enabled)
                    Button("编辑", systemImage: "pencil") { editor = EditorItem(source: source) }
                    Divider()
                }
                Button("移除订阅", systemImage: "trash", role: .destructive) { removing = source }
            }.disabled(busy)
        }.padding(u(20)).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: u(16)))
    }
}

extension View {
    @ViewBuilder func entryStyle() -> some View {
        #if os(tvOS)
        self.autocorrectionDisabled().textInputAutocapitalization(.never)
        #else
        self.textFieldStyle(.plain).font(.ui(size: 17)).padding(14)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.13)))
        #endif
    }
}

struct Editor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let existing: Subscription?
    let done: () -> Void
    @State private var name: String
    @State private var address: String
    @State private var issue: String?
    @State private var operation: Task<Void, Never>?
    init(existing: Subscription?, done: @escaping () -> Void) {
        self.existing = existing
        self.done = done
        _name = State(initialValue: existing?.name ?? "")
        _address = State(initialValue: existing?.url.absoluteString ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: u(14)) {
            Text(existing == nil ? "添加订阅" : "编辑订阅").font(.ui(size: u(26), weight: .bold))
            Text("订阅名称").foregroundStyle(Color.muted).padding(.top, u(8))
            TextField("选填，默认使用域名", text: $name).entryStyle()
            Text("M3U / M3U8 地址").foregroundStyle(Color.muted)
            TextField("https://", text: $address)
                #if os(tvOS)
                .keyboardType(.URL)
                #endif
                .entryStyle().onSubmit { submit() }
            if let issue {
                Text(issue).foregroundStyle(Color.warning)
            } else {
                #if os(tvOS)
                Text("可以使用 iPhone 的 Apple TV 键盘粘贴长链接。").foregroundStyle(Color.muted)
                #else
                Text("添加前会验证链接。带有访问凭证的链接请妥善保管。").foregroundStyle(Color.muted)
                #endif
            }
            HStack(spacing: u(14)) {
                Spacer()
                if operation != nil { ProgressView() }
                Action("取消", "xmark") { operation?.cancel(); dismiss() }
                Action(operation == nil ? "验证并保存" : "正在读取", "checkmark", primary: true) { submit() }
                    .disabled(operation != nil || address.isEmpty)
            }.padding(.top, u(12))
        }.font(.ui(size: u(16))).padding(u(36)).frame(width: u(640)).background(Backdrop())
        .onDisappear { operation?.cancel() }
    }

    private func submit() {
        guard operation == nil else { return }
        guard let url = Playlist.webURL(address) else { issue = SourceError.badURL.localizedDescription; return }
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = Subscription(id: existing?.id ?? UUID(), name: label.isEmpty ? url.host ?? "订阅" : label,
                                  url: url, enabled: existing?.enabled ?? true)
        operation = Task {
            issue = nil
            defer { operation = nil }
            do { try await store.save(source); done() }
            catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}
