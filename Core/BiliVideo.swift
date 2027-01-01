import Foundation

struct BiliVideo: Identifiable, Decodable, Equatable {
    let bvid: String
    let title: String
    let author: String
    let duration: String
    let pic: String?
    var id: String { bvid }
    var cover: URL? { Self.coverURL(pic) }
    private enum CodingKeys: String, CodingKey { case bvid, title, author, duration, pic }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bvid = try c.decode(String.self, forKey: .bvid)
        title = Self.plainTitle(try c.decode(String.self, forKey: .title))
        author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        duration = (try? c.decode(String.self, forKey: .duration)) ?? ""
        pic = try c.decodeIfPresent(String.self, forKey: .pic)
    }
    static func coverURL(_ text: String?) -> URL? {
        guard let text else { return nil }
        let normalized = text.hasPrefix("//") ? "https:" + text : text
        guard let url = URL(string: normalized), url.scheme == "https", url.host != nil else { return nil }
        return url
    }
    static func plainTitle(_ text: String) -> String {
        var value = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        // Search highlights are markup; render only text, never execute HTML.
        for (entity, literal) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&amp;", "&")] {
            value = value.replacingOccurrences(of: entity, with: literal)
        }
        return value
    }
    static func identifier(from raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate: String
        if let url = URL(string: text), ["www.bilibili.com", "bilibili.com", "m.bilibili.com"].contains(url.host?.lowercased() ?? ""),
           ["https", "http"].contains(url.scheme ?? ""), url.pathComponents.count >= 3, url.pathComponents[1] == "video" {
            candidate = url.pathComponents[2]
        } else { candidate = text }
        return candidate.range(of: "^BV[A-Za-z0-9]{10}$", options: .regularExpression) != nil ? candidate : nil
    }
}

struct BiliVideoResults: Decodable {
    let result: [BiliVideo]
    let numPages: Int
    let numResults: Int
}

struct BiliVideoDetail: Identifiable, Decodable {
    let bvid: String
    let title: String
    let pic: String?
    let owner: Owner
    let pages: [Part]
    var id: String { bvid }
    struct Owner: Decodable { let name: String }
    struct Part: Decodable, Identifiable {
        let cid: Int64
        let page: Int
        let part: String
        let duration: Int
        let first_frame: String?
        var id: Int64 { cid }
        var durationText: String {
            duration >= 3600 ? String(format: "%d:%02d:%02d", duration / 3600, duration / 60 % 60, duration % 60)
                : String(format: "%d:%02d", duration / 60, duration % 60)
        }
    }
}

struct BiliVideoSource {
    let url: URL
    let quality: Int
    var qualityText: String {
        switch quality { case 16: return "360P"; case 32: return "480P"; case 64: return "720P"; case 80: return "1080P"; default: return "" }
    }
}

struct BiliVideoPlayInfo: Decodable {
    let quality: Int?
    let format: String?
    let durl: [Segment]?
    struct Segment: Decodable { let url: String; let backup_url: [String]? }
    func source() throws -> BiliVideoSource {
        guard format?.lowercased().contains("mp4") == true, let segments = durl, segments.count == 1 else {
            throw BiliError.unsupportedVideo
        }
        let segment = segments[0]
        for raw in [segment.url] + (segment.backup_url ?? []) {
            if let url = URL(string: raw), url.scheme == "https", url.host != nil {
                return BiliVideoSource(url: url, quality: quality ?? 0)
            }
        }
        throw BiliError.unsupportedVideo
    }
}

/// Part selection uses the same wraparound order as live channels, while a
/// preview remains separate from the part that is actually playing.
struct BiliPartLineup {
    let parts: [BiliVideoDetail.Part]
    private(set) var index = 0
    init?(_ parts: [BiliVideoDetail.Part]) {
        guard !parts.isEmpty else { return nil }
        self.parts = parts
    }
    var current: BiliVideoDetail.Part { parts[index] }
    var count: Int { parts.count }
    func offset(by amount: Int) -> BiliPartLineup {
        var next = self
        next.index = (index + amount % count + count) % count
        return next
    }
}
