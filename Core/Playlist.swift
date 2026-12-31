import Foundation
import CryptoKit
import CoreFoundation

struct Subscription: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var url: URL
    var enabled = true
}

struct Channel: Identifiable, Codable, Hashable {
    let id: String
    let sourceID: UUID
    let title: String
    let group: String
    let logo: URL?
    let stillURL: URL?
    let url: URL

    init(sourceID: UUID, title: String, group: String, logo: URL?, stillURL: URL? = nil, url: URL) {
        self.sourceID = sourceID
        self.title = title
        self.group = group.isEmpty ? "未分组" : group
        self.logo = logo
        self.stillURL = stillURL
        self.url = url
        // Keep alternative streams and identical channels from different subscriptions distinct.
        let key = [sourceID.uuidString, title, url.absoluteString].joined(separator: "\n")
        self.id = Data(SHA256.hash(data: Data(key.utf8))).base64EncodedString()
    }
}

enum SourceError: LocalizedError, Equatable {
    case badURL, invalidList, duplicate, tooLarge, badEncoding, http(Int), offline, storage
    var errorDescription: String? {
        switch self {
        case .badURL: return "请填写完整的 http:// 或 https:// 订阅地址。"
        case .invalidList: return "没有找到可用频道，请检查链接是否为 M3U 列表或 HLS 播放地址。"
        case .duplicate: return "已添加过这个地址。"
        case .tooLarge: return "列表超过 16 MB，请拆分订阅。"
        case .badEncoding: return "无法识别列表编码，请使用 UTF-8。"
        case .http(let code): return "订阅服务器返回 HTTP \(code)，请检查地址与访问权限。"
        case .offline: return "无法连接订阅服务器，请检查网络或地址。"
        case .storage: return "无法保存配置，请检查本机存储。"
        }
    }
}

enum Playlist {
    static let maxSize = 16 * 1024 * 1024
    private static let attributes = try! NSRegularExpression(
        pattern: #"(?i)(?:^|\s)(group-title|tvg-name|tvg-logo|tvg-snapshot)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s]+))"#
    )

    static func webURL(_ raw: String, relativeTo base: URL? = nil) -> URL? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains("\n"), !value.contains("\r"),
              let url = URL(string: value, relativeTo: base)?.absoluteURL,
              let host = url.host, !host.isEmpty, !host.contains(" "),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    static func parse(_ data: Data, source: Subscription, resolvedURL: URL? = nil) throws -> [Channel] {
        guard data.count <= maxSize else { throw SourceError.tooLarge }
        let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        let encoding: String.Encoding = data.starts(with: [0xff,0xfe]) || data.starts(with: [0xfe,0xff]) ? .utf16 : .utf8
        guard let body = String(data: data, encoding: encoding) ?? String(data: data, encoding: gb) else {
            throw SourceError.badEncoding
        }
        let base = resolvedURL ?? source.url
        var channels = [Channel]()
        var seen = Set<String>()
        var pending: (title: String, group: String, logo: URL?, still: URL?)?
        var group = ""
        var header = false
        var isHLS = false
        var hasMedia = false
        var variantNext = false
        var hasStream = false
        for raw in body.drop(while: { $0 == "\u{feff}" }).split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("#EXTM3U") {
                header = true
            } else if line.hasPrefix("#EXT-X-") {
                if line.hasPrefix("#EXT-X-STREAM-INF:") {
                    variantNext = true
                    isHLS = true
                } else if line.hasPrefix("#EXT-X-TARGETDURATION:") || line.hasPrefix("#EXT-X-MEDIA-SEQUENCE:") {
                    isHLS = true
                } else if line.hasPrefix("#EXT-X-PART:") {
                    isHLS = true
                    hasMedia = true
                }
            } else if line.hasPrefix("#EXTINF:") {
                pending = metadata(line, base: base)
            } else if line.hasPrefix("#EXTGRP:") {
                group = String(line.dropFirst(8)).trimmingCharacters(in: .whitespaces)
            } else if !line.hasPrefix("#") {
                defer { pending = nil; variantNext = false }
                guard !line.contains("<"), !line.contains(">"),
                      let url = webURL(line, relativeTo: header || pending != nil ? base : nil) else { continue }
                hasStream = hasStream || variantNext
                hasMedia = hasMedia || pending != nil
                if isHLS { continue }
                guard pending != nil || webURL(line) != nil || line.hasPrefix("/") ||
                        line.contains("/") || !url.pathExtension.isEmpty else { continue }
                let fallback = url.deletingPathExtension().lastPathComponent.removingPercentEncoding ?? ""
                let name = pending?.title ?? ""
                let section = pending?.group ?? ""
                let item = Channel(sourceID: source.id,
                    title: name.isEmpty ? (fallback.isEmpty ? source.name : fallback) : name,
                    group: section.isEmpty ? group : section, logo: pending?.logo,
                    stillURL: pending?.still, url: url)
                if seen.insert(item.id).inserted { channels.append(item) }
            }
        }
        // A master or media manifest is one channel. AVPlayer chooses variants and fetches segments.
        if isHLS {
            guard header, hasStream || hasMedia else { throw SourceError.invalidList }
            return [Channel(sourceID: source.id, title: source.name, group: "直播", logo: nil, url: source.url)]
        }
        guard !channels.isEmpty else { throw SourceError.invalidList }
        return channels
    }

    private static func metadata(_ line: String, base: URL) -> (String, String, URL?, URL?) {
        var quote: Character?
        let comma = line.firstIndex { char in
            if char == quote { quote = nil }
            else if quote == nil && (char == "\"" || char == "'") { quote = char }
            return char == "," && quote == nil
        }
        let head = String(line[..<(comma ?? line.endIndex)])
        let title = comma.map { line[line.index(after: $0)...].trimmingCharacters(in: .whitespaces) } ?? ""
        let ns = head as NSString
        var fields: [String: String] = [:]
        for match in attributes.matches(in: head, range: NSRange(location: 0, length: ns.length)) {
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            for index in 2...4 where match.range(at: index).location != NSNotFound {
                fields[key] = ns.substring(with: match.range(at: index)).trimmingCharacters(in: .whitespaces)
            }
        }
        return (title.isEmpty ? fields["tvg-name"] ?? "" : title, fields["group-title"] ?? "",
                fields["tvg-logo"].flatMap { webURL($0, relativeTo: base) },
                fields["tvg-snapshot"].flatMap { webURL($0, relativeTo: base) })
    }
}
