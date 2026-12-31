#if os(macOS)
import Network
import SwiftUI

/// Read-only HTTP endpoint. Only the random playlist path is served.
@MainActor
final class PlaylistShare: ObservableObject {
    @Published private(set) var address: String?
    @Published private(set) var starting = false
    @Published private(set) var error: String?
    private var listener: NWListener?
    private var body = Data()
    private var route = ""
    private var clients: [ObjectIdentifier: NWConnection] = [:]

    func update(_ library: Library) {
        guard listener != nil else { return }
        if library.channels.isEmpty { stop(); return }
        body = library.export()
    }

    func start(_ library: Library, loopback: Bool = false) {
        stop()
        error = nil
        guard !library.channels.isEmpty else { error = "请先添加并启用订阅。"; return }
        guard let ip = loopback ? "127.0.0.1" : Self.lanAddress() else {
            error = "未找到可用的局域网 IPv4 地址，请检查 Wi-Fi 或网线。"
            return
        }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let port: NWEndpoint.Port = loopback ? .any : 9876
        parameters.requiredLocalEndpoint = .hostPort(host: .init(ip), port: port)
        do {
            let service = try NWListener(using: parameters)
            listener = service
            route = "/\(library.settings.shareKey)/channels.m3u"
            body = library.export()
            starting = true
            service.stateUpdateHandler = { [weak self, weak service] state in
                Task { @MainActor in
                    guard let self, let service, self.listener === service else { return }
                    switch state {
                    case .ready:
                        guard let port = service.port else { self.stop(); return }
                        self.address = "http://\(ip):\(port.rawValue)" + self.route
                        self.starting = false
                    case .failed, .waiting:
                        self.stop()
                        self.error = "无法开启分享，请检查局域网权限和 9876 端口。"
                    default: break
                    }
                }
            }
            service.newConnectionHandler = { [weak self, weak service] connection in
                Task { @MainActor in
                    guard let self, let service, self.listener === service,
                          self.clients.count < 12, case .hostPort(.ipv4(let peer), _) = connection.endpoint,
                          Self.isLocal(peer.rawValue, loopback: loopback) else { connection.cancel(); return }
                    let id = ObjectIdentifier(connection)
                    self.clients[id] = connection
                    connection.start(queue: .main)
                    self.read(connection, bytes: Data())
                    DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self, weak connection = connection] in
                        if let connection { self?.finish(connection) }
                    }
                }
            }
            service.start(queue: .main)
        } catch { self.error = "无法开启本机分享。" }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        for connection in clients.values { connection.cancel() }
        clients = [:]
        starting = false
        address = nil
        body = Data()
        route = ""
    }

    private func finish(_ connection: NWConnection) {
        clients[ObjectIdentifier(connection)] = nil
        connection.cancel()
    }

    private func read(_ connection: NWConnection, bytes: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192 - bytes.count) { [weak self] data, _, done, error in
            Task { @MainActor in
                guard let self, self.clients[ObjectIdentifier(connection)] != nil else { return }
                guard let data, error == nil else { self.finish(connection); return }
                let request = bytes + data
                guard request.range(of: Data("\r\n\r\n".utf8)) != nil else {
                    if done || request.count >= 8192 { self.finish(connection) }
                    else { self.read(connection, bytes: request) }
                    return
                }
                let parts = String(decoding: request, as: UTF8.self).prefix(while: { !$0.isNewline }).split(separator: " ")
                let ok = parts.count == 3 && (parts[0] == "GET" || parts[0] == "HEAD") && parts[1] == self.route
                let status = ok ? "200 OK" : "404 Not Found"
                let length = ok ? self.body.count : 0
                let header = "HTTP/1.1 \(status)\r\nContent-Type: audio/x-mpegurl; charset=utf-8\r\nContent-Length: \(length)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
                var response = Data(header.utf8)
                if ok && parts[0] == "GET" { response.append(self.body) }
                connection.send(content: response, completion: .contentProcessed { [weak self] _ in
                    Task { @MainActor in self?.finish(connection) }
                })
            }
        }
    }

    private static func isLocal(_ bytes: Data, loopback: Bool) -> Bool {
        guard bytes.count == 4 else { return false }
        if loopback { return bytes[0] == 127 }
        return bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) ||
            (bytes[0] == 192 && bytes[1] == 168)
    }
    private static func lanAddress() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return nil }
        defer { freeifaddrs(head) }
        for entry in sequence(first: head, next: { $0.pointee.ifa_next }) {
            let item = entry.pointee
            guard let addr = item.ifa_addr, addr.pointee.sa_family == AF_INET,
                  String(cString: item.ifa_name).hasPrefix("en"),
                  item.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0,
                  let ip = IPv4Address(String(cString: name)), isLocal(ip.rawValue, loopback: false) else { continue }
            return String(cString: name)
        }
        return nil
    }
}

struct SharePanel: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @ObservedObject var share: PlaylistShare
    @State private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("分享给 APTV", systemImage: "airplayvideo").font(.system(size: 24, weight: .bold))
            Text("将已启用的 \(store.library.active.count) 个订阅合成一条 M3U 链接，共 \(store.library.channels.count) 个频道。在同一局域网的 APTV 中添加该链接，更新列表时请保持 LumaDial TV 打开。")
                .font(.system(size: 16)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            if let address = share.address {
                Text(address).font(.system(size: 15, design: .monospaced)).textSelection(.enabled)
                    .foregroundStyle(Color.sea).padding(14).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            }
            Text("仅在可信网络中开启。分享通过 HTTP 传输，拿到链接的局域网设备能读取频道地址及其中的访问凭证。关闭分享后不再提供列表。")
                .font(.system(size: 14)).lineSpacing(4).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            if let error = share.error { Text(error).foregroundStyle(Color.warning) }
            HStack {
                Action("完成", "checkmark") { dismiss() }
                Spacer()
                if let address = share.address {
                    Action("停止分享", "stop.fill") { share.stop(); copied = false }
                    Action(copied ? "已复制" : "复制链接", "doc.on.doc", primary: true) {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(address, forType: .string)
                    }
                } else {
                    Action("开启局域网分享", "wifi", primary: true) { share.start(store.library) }
                        .disabled(share.starting || store.library.channels.isEmpty)
                }
            }
        }.padding(32).frame(width: 600).background(Backdrop())
    }
}
#endif
