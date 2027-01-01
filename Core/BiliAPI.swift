import Foundation

enum BiliError: LocalizedError {
    case service(Int, String), invalidResponse, invalidRoom, offline, unsupportedStream, unsupportedVideo, http(Int)
    var errorDescription: String? {
        switch self {
        case .service(let code, let message):
            return code == -101 ? "登录已失效，请重新扫码登录。" : "Bilibili：\(message)（\(code)）"
        case .invalidResponse: return "Bilibili 返回的数据无法识别，请稍后重试。"
        case .invalidRoom: return "请输入直播间房间号，或 live.bilibili.com 的直播间链接。"
        case .offline: return "该直播间尚未开播。"
        case .unsupportedStream: return "当前没有可供 Apple TV 播放的 HLS 线路。"
        case .unsupportedVideo: return "该视频暂未提供兼容的播放线路，或当前账号无权观看。"
        case .http(let status): return "Bilibili 返回 HTTP \(status)，请稍后重试或检查账号访问权限。"
        }
    }
}

struct BiliEnvelope<Value: Decodable>: Decodable {
    let code: Int
    let message: String?
    let data: Value?
    private enum CodingKeys: String, CodingKey { case code, message, data }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decode(Int.self, forKey: .code)
        message = try? c.decode(String.self, forKey: .message)
        // Error payloads have a different shape (for example a logged-out nav).
        data = code == 0 ? try c.decodeIfPresent(Value.self, forKey: .data) : nil
    }
    func value() throws -> Value {
        guard code == 0 else { throw BiliError.service(code, message ?? "请求失败") }
        guard let data else { throw BiliError.invalidResponse }
        return data
    }
}

struct BiliQR: Decodable {
    let url: URL
    let qrcode_key: String
}

struct BiliPoll: Decodable {
    let code: Int
    let message: String
    var state: State {
        switch code {
        case 0: return .confirmed
        case 86101: return .waiting
        case 86090: return .scanned
        case 86038: return .expired
        default: return .failed
        }
    }
    enum State { case waiting, scanned, confirmed, expired, failed }
}

struct BiliUser: Decodable {
    let mid: Int64
    let uname: String
    let isLogin: Bool
}

struct BiliRoom: Identifiable, Decodable, Equatable {
    let id: Int64
    let title: String
    let owner: String
    let live: Bool
    enum CodingKeys: String, CodingKey { case room_id, roomid, title, uname, live_status }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int64.self, forKey: .room_id) ?? c.decode(Int64.self, forKey: .roomid)
        title = BiliVideo.plainTitle(try c.decodeIfPresent(String.self, forKey: .title) ?? "直播间 \(id)")
        owner = BiliVideo.plainTitle(try c.decodeIfPresent(String.self, forKey: .uname) ?? "房间 \(id)")
        live = try c.decodeIfPresent(Int.self, forKey: .live_status).map { $0 == 1 } ?? true
    }
    static func number(from raw: String) throws -> Int64 {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let number: String
        if let url = URL(string: text), url.host?.lowercased() == "live.bilibili.com",
           url.scheme == "https" || url.scheme == "http" {
            number = url.pathComponents.dropFirst().first ?? ""
        } else { number = text }
        guard !number.isEmpty, number.allSatisfy({ $0.isASCII && $0.isNumber }),
              let id = Int64(number), id > 0 else { throw BiliError.invalidRoom }
        return id
    }
}

struct BiliLiveResults: Decodable {
    let result: [BiliRoom]
    let numPages: Int
    let numResults: Int
}

struct BiliRecommendations: Decodable { let recommend_room_list: [BiliRoom] }
struct BiliFollowing: Decodable { let list: [BiliRoom] }

struct BiliPlayInfo: Decodable {
    let live_status: Int
    let encrypted: Bool?
    let pwd_verified: Bool?
    let is_locked: Bool?
    let is_hidden: Bool?
    let playurl_info: PlayURLInfo?
    struct PlayURLInfo: Decodable { let playurl: PlayURL? }
    struct PlayURL: Decodable { let stream: [Stream] }
    struct Stream: Decodable { let protocol_name: String; let format: [Format] }
    struct Format: Decodable { let format_name: String; let codec: [Codec] }
    struct Codec: Decodable { let codec_name: String; let base_url: String; let url_info: [Host] }
    struct Host: Decodable { let host: String; let extra: String }

    func hlsURL() throws -> URL {
        guard live_status == 1 else { throw BiliError.offline }
        guard is_locked != true, is_hidden != true, !(encrypted == true && pwd_verified != true) else {
            throw BiliError.service(-403, "该直播间限制访问")
        }
        for stream in playurl_info?.playurl?.stream ?? [] where stream.protocol_name == "http_hls" {
            for format in stream.format where ["ts", "fmp4"].contains(format.format_name) {
                for codec in format.codec where codec.codec_name == "avc" {
                    for host in codec.url_info {
                        if let url = URL(string: host.host + codec.base_url + host.extra),
                           url.scheme == "https", url.host != nil { return url }
                    }
                }
            }
        }
        throw BiliError.unsupportedStream
    }
}

/// Isolated cookie storage: account cookies never enter the shared URLSession,
/// subscription exports, diagnostic output, or media CDN requests.
final class BiliAPI {
    let session: URLSession
    private var webPrepared = false
    init(session: URLSession? = nil) {
        if let session { self.session = session }
        else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 30
            config.httpCookieAcceptPolicy = .always
            self.session = URLSession(configuration: config)
        }
    }
    func get<T: Decodable>(_ host: String, _ path: String, query: [URLQueryItem] = []) async throws -> T {
        guard ["passport.bilibili.com", "api.bilibili.com", "api.live.bilibili.com"].contains(host) else {
            throw BiliError.invalidResponse
        }
        var parts = URLComponents()
        parts.scheme = "https"; parts.host = host; parts.path = path; parts.queryItems = query.isEmpty ? nil : query
        guard let url = parts.url else { throw BiliError.invalidResponse }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 LumaDialTV/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue(host == "api.bilibili.com" ? "https://www.bilibili.com/" : "https://live.bilibili.com/", forHTTPHeaderField: "Referer")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, data.count < 8 * 1024 * 1024 else { throw BiliError.invalidResponse }
        guard (200...299).contains(http.statusCode) else { throw BiliError.http(http.statusCode) }
        return try JSONDecoder().decode(BiliEnvelope<T>.self, from: data).value()
    }
    func qr() async throws -> BiliQR { try await get("passport.bilibili.com", "/x/passport-login/web/qrcode/generate") }
    func poll(_ key: String) async throws -> BiliPoll {
        try await get("passport.bilibili.com", "/x/passport-login/web/qrcode/poll", query: [.init(name: "qrcode_key", value: key)])
    }
    func user() async throws -> BiliUser { try await get("api.bilibili.com", "/x/web-interface/nav") }
    func recommendations() async throws -> [BiliRoom] {
        let result: BiliRecommendations = try await get("api.live.bilibili.com", "/xlive/web-interface/v1/webMain/getList", query: [.init(name: "platform", value: "web")])
        var seen = Set<Int64>()
        return result.recommend_room_list.filter { seen.insert($0.id).inserted }
    }
    func following() async throws -> [BiliRoom] {
        let result: BiliFollowing = try await get("api.live.bilibili.com", "/xlive/web-ucenter/v1/xfetter/GetWebList", query: [.init(name: "page", value: "1"), .init(name: "page_size", value: "30")])
        return result.list.filter(\.live)
    }
    func room(_ id: Int64) async throws -> BiliRoom {
        try await get("api.live.bilibili.com", "/room/v1/Room/get_info", query: [.init(name: "room_id", value: String(id))])
    }
    func stream(_ id: Int64) async throws -> URL {
        let result: BiliPlayInfo = try await get("api.live.bilibili.com", "/xlive/web-room/v2/index/getRoomPlayInfo", query: [
            .init(name: "room_id", value: String(id)), .init(name: "protocol", value: "0,1"),
            .init(name: "format", value: "0,1,2"), .init(name: "codec", value: "0"),
            .init(name: "qn", value: "150"), .init(name: "platform", value: "web"), .init(name: "ptype", value: "8")
        ])
        return try result.hlsURL()
    }
    func clearCookies() {
        webPrepared = false
        for cookie in session.configuration.httpCookieStorage?.cookies ?? [] {
            session.configuration.httpCookieStorage?.deleteCookie(cookie)
        }
    }

    /// Receive ordinary first-party web cookies. No fingerprint generation,
    /// challenge solving, request-signature reconstruction, or fallback proxy.
    func prepareWebSession() async throws {
        guard !webPrepared else { return }
        var request = URLRequest(url: URL(string: "https://www.bilibili.com/")!)
        request.setValue("Mozilla/5.0 LumaDialTV/1.0", forHTTPHeaderField: "User-Agent")
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw BiliError.invalidResponse }
        guard (200...299).contains(http.statusCode) else { throw BiliError.http(http.statusCode) }
        webPrepared = true
    }
    func searchLiveRooms(_ keyword: String, page: Int = 1) async throws -> BiliLiveResults {
        let keyword = String(keyword.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        guard !keyword.isEmpty else { return BiliLiveResults(result: [], numPages: 0, numResults: 0) }
        try await prepareWebSession()
        return try await get("api.bilibili.com", "/x/web-interface/search/type", query: [
            .init(name: "search_type", value: "live_room"), .init(name: "keyword", value: keyword),
            .init(name: "page", value: String(max(1, page)))
        ])
    }
    func searchVideos(_ keyword: String, page: Int = 1) async throws -> BiliVideoResults {
        let keyword = String(keyword.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        guard !keyword.isEmpty else { return BiliVideoResults(result: [], numPages: 0, numResults: 0) }
        try await prepareWebSession()
        return try await get("api.bilibili.com", "/x/web-interface/search/type", query: [
            .init(name: "search_type", value: "video"), .init(name: "keyword", value: keyword),
            .init(name: "page", value: String(max(1, page))), .init(name: "page_size", value: "20")
        ])
    }
    func video(_ bvid: String) async throws -> BiliVideoDetail {
        try await get("api.bilibili.com", "/x/web-interface/view", query: [.init(name: "bvid", value: bvid)])
    }
    func videoSource(_ bvid: String, cid: Int64) async throws -> BiliVideoSource {
        let info: BiliVideoPlayInfo = try await get("api.bilibili.com", "/x/player/playurl", query: [
            .init(name: "bvid", value: bvid), .init(name: "cid", value: String(cid)),
            .init(name: "qn", value: "64"), .init(name: "fnval", value: "1"),
            .init(name: "fnver", value: "0"), .init(name: "fourk", value: "0"), .init(name: "platform", value: "html5")
        ])
        return try info.source()
    }
}
