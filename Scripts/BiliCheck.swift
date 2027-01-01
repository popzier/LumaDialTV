import Foundation

/// Metadata-only check. Does not log credentials or fetch media manifests/segments.
@main
struct BiliCheck {
    static func main() async throws {
        let api = BiliAPI()
        let qr = try await api.qr()
        guard qr.url.scheme == "https", ["passport.bilibili.com", "account.bilibili.com"].contains(qr.url.host ?? ""), !qr.qrcode_key.isEmpty else { throw BiliError.invalidResponse }
        print("PASS login QR response (URL and key omitted)")
        let expired = try await api.poll("invalid-test-key")
        guard expired.state == .expired else { throw BiliError.invalidResponse }
        print("PASS expired QR response")
        let rooms = try await api.recommendations()
        guard !rooms.isEmpty else { throw BiliError.invalidResponse }
        print("PASS recommended live room metadata")
        let room = try await api.room(rooms[0].id)
        guard room.id > 0 else { throw BiliError.invalidResponse }
        if room.live {
            let stream = try await api.stream(room.id)
            guard stream.scheme == "https" else { throw BiliError.invalidResponse }
            print("PASS HLS playback descriptor; media was not requested")
        } else { print("SKIP first recommended room has ended") }
        do {
            _ = try await api.following()
            throw BiliError.invalidResponse
        } catch BiliError.service(-101, _) { print("PASS following requires login") }
    }
}
