import SwiftUI
#if os(tvOS)
import UIKit
#endif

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
        .frame(maxWidth: u(800))
        .frame(maxWidth: .infinity, alignment: .center)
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
                }.foregroundStyle(.white.opacity(0.75)).font(.ui(size: u(14)))
                if let issue = store.errors[source.id], source.enabled {
                    Text(issue + (snapshot == nil ? "" : " 已保留上次列表。"))
                        .font(.ui(size: u(14))).foregroundStyle(Color.warning)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            #if os(tvOS)
            Action(source.enabled ? "已启用" : "已停用", source.enabled ? "checkmark.circle" : "pause.circle", selected: source.enabled) {
                store.toggle(source.id)
            }
            .disabled(busy)
            .accessibilityLabel(source.name + (source.enabled ? "，已启用" : "，已停用"))
            .accessibilityHint(source.enabled ? "按下停用此订阅" : "按下启用此订阅")
            #else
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
            #endif
            MoreMenu(label: "\(source.name)的更多操作") {
                if source.testList == nil {
                    Button("刷新", systemImage: "arrow.clockwise") { Task { await store.refresh(source.id) } }
                        .disabled(!source.enabled)
                    Button("编辑", systemImage: "pencil") { editor = EditorItem(source: source) }
                    Divider()
                }
                Button("移除订阅", systemImage: "trash", role: .destructive) { removing = source }
            }.disabled(busy)
        }
        .foregroundStyle(.white)
        .padding(u(24))
        .background(.white.opacity(0.01), in: RoundedRectangle(cornerRadius: u(36), style: .continuous))
        .controlGlass(in: RoundedRectangle(cornerRadius: u(36), style: .continuous))
    }
}

#if os(tvOS)
// Keep the form's focus surface separate from tvOS's keyboard text field.
struct TVGlassEntry: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var isURL = false
    var initiallyFocused = false
    var onSubmit: (() -> Void)? = nil
    @FocusState private var focused: Bool
    @State private var keyboardRequest = 0

    var body: some View {
        Button { keyboardRequest += 1 } label: {
            HStack(spacing: u(12)) {
                Text(text.isEmpty ? placeholder : text)
                    .foregroundStyle(.white.opacity(text.isEmpty ? 0.65 : 1))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Image(systemName: isURL ? "link" : "pencil")
                    .foregroundStyle(.white.opacity(0.65))
            }
            .font(.ui(size: u(17)))
            .padding(.horizontal, u(20))
            .frame(height: u(54))
        }
        .buttonStyle(GlassControlStyle())
        .focusEffectDisabled()
        .focused($focused)
        .task {
            if initiallyFocused {
                await Task.yield()
                focused = true
            }
        }
        .accessibilityLabel(title)
        .accessibilityValue(text.isEmpty ? placeholder : text)
        .accessibilityHint("按下打开键盘")
        .background {
            TVKeyboardField(text: $text, request: keyboardRequest, title: title, isURL: isURL, onSubmit: onSubmit, onEditingEnded: { focused = true })
                .opacity(0.02).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

private struct TVKeyboardField: UIViewRepresentable {
    @Binding var text: String
    let request: Int
    let title: String
    let isURL: Bool
    let onSubmit: (() -> Void)?
    let onEditingEnded: () -> Void

    final class Field: UITextField {
        override var canBecomeFocused: Bool { false }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.placeholder = title
        field.keyboardType = isURL ? .URL : .default
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.returnKeyType = onSubmit == nil ? .done : .search
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }
    func updateUIView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
        if request != context.coordinator.lastRequest {
            context.coordinator.lastRequest = request
            // tvOS may keep the field as first responder after Back closes
            // its keyboard. Start a fresh session for every explicit press.
            context.coordinator.acceptsSubmission = false
            field.resignFirstResponder()
            DispatchQueue.main.async { field.becomeFirstResponder() }
        }
    }
    static func dismantleUIView(_ field: Field, coordinator: Coordinator) {
        field.delegate = nil
        field.resignFirstResponder()
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: TVKeyboardField
        var lastRequest = 0
        var acceptsSubmission = false
        init(_ parent: TVKeyboardField) { self.parent = parent }
        @objc func changed(_ field: UITextField) { parent.text = field.text ?? "" }
        func textFieldDidBeginEditing(_ field: UITextField) { acceptsSubmission = true }
        func textFieldDidEndEditing(_ field: UITextField, reason: UITextField.DidEndEditingReason) {
            parent.text = field.text ?? ""
            guard acceptsSubmission else { return }
            acceptsSubmission = false
            // tvOS's onscreen keyboard can commit without sending Return.
            // Restore the entry's focus after either completion or cancellation.
            let ended = parent.onEditingEnded
            let submit = reason == .committed ? parent.onSubmit : nil
            DispatchQueue.main.async { ended(); submit?() }
        }
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}
#endif

private struct SubscriptionEntryStyle: ViewModifier {
    @Environment(\.isFocused) private var focused
    func body(content: Content) -> some View {
        #if os(tvOS)
        content
            .font(.ui(size: u(17)))
            .foregroundStyle(.primary)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
        #else
        content
            .textFieldStyle(.plain)
            .font(.ui(size: u(17)))
            .foregroundStyle(.white)
            .tint(.white)
            .padding(.horizontal, u(20))
            .frame(height: u(56))
            .background(.white.opacity(focused ? 0.16 : 0.04), in: RoundedRectangle(cornerRadius: u(20)))
            .controlGlass(in: RoundedRectangle(cornerRadius: u(20), style: .continuous))
            .focusEffectDisabled()
        #endif
    }
}

extension View {
    func entryStyle() -> some View { modifier(SubscriptionEntryStyle()) }
}

struct Editor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let existing: Subscription?
    let done: () -> Void
    let cancel: (() -> Void)?
    @Namespace private var editorFocus
    #if os(tvOS)
    @Environment(\.resetFocus) private var resetFocus
    #endif
    @State private var name: String
    @State private var address: String
    @State private var issue: String?
    @State private var operation: Task<Void, Never>?
    init(existing: Subscription?, cancel: (() -> Void)? = nil, done: @escaping () -> Void) {
        self.existing = existing
        self.cancel = cancel
        self.done = done
        _name = State(initialValue: existing?.name ?? "")
        _address = State(initialValue: existing?.url.absoluteString ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: u(18)) {
            Text(existing == nil ? "添加订阅" : "编辑订阅").font(.ui(size: u(26), weight: .bold))
            Text("订阅名称 · 选填").foregroundStyle(.white.opacity(0.78)).padding(.top, u(8))
            #if os(tvOS)
            TVGlassEntry(title: "订阅名称", placeholder: "默认使用订阅域名", text: $name, initiallyFocused: true)
                .prefersDefaultFocus(true, in: editorFocus)
            #else
            TextField("订阅名称", text: $name, prompt: Text("默认使用订阅域名")).entryStyle()
            #endif
            Text("M3U / M3U8 地址").foregroundStyle(.white.opacity(0.78))
            #if os(tvOS)
            TVGlassEntry(title: "订阅链接", placeholder: "https://", text: $address, isURL: true)
            #else
            TextField("订阅链接", text: $address, prompt: Text("https://"))
                .entryStyle().onSubmit { submit() }
            #endif
            if let issue {
                Text(issue).foregroundStyle(Color.orange)
            } else {
                #if os(tvOS)
                Label("使用 iPhone 的 Apple TV 键盘粘贴订阅链接", systemImage: "iphone").foregroundStyle(.white.opacity(0.70))
                #else
                Text("保存前将验证链接并读取频道列表。").foregroundStyle(.white.opacity(0.70))
                #endif
            }
            HStack(spacing: u(14)) {
                Spacer()
                if operation != nil { ProgressView() }
                Action("取消", "xmark") { close() }
                Action(operation == nil ? "验证并保存" : "正在读取", "checkmark", primary: true) { submit() }
                    .disabled(operation != nil || address.isEmpty)
            }.padding(.top, u(12))
        }
        .font(.ui(size: u(16)))
        .foregroundStyle(.white)
        .padding(u(36))
        .frame(width: u(640))
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: u(40), style: .continuous))
        .controlGlass(in: RoundedRectangle(cornerRadius: u(40), style: .continuous))
        .environment(\.colorScheme, .dark)
        #if os(tvOS)
        .focusScope(editorFocus)
        .focusSection()
        .onAppear { resetFocus(in: editorFocus) }
        .onExitCommand { close() }
        #else
        .presentationBackground(.clear)
        #endif
        .onDisappear { operation?.cancel() }
    }

    private func close() {
        operation?.cancel()
        if let cancel { cancel() } else { dismiss() }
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
