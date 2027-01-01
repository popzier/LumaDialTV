import Foundation

/// Text metadata only; never requests video or audio media files.
@main
struct BiliVideoCheck {
    static func main() async {
        let api = BiliAPI()
        do {
            let result = try await api.searchVideos("SwiftUI")
            print("PASS video search; result count: \(result.result.count)")
        } catch { print("SEARCH: \(error.localizedDescription)") }
        do {
            let video = try await api.video("BV1TV4y1K7Ew")
            guard let part = video.pages.first else { throw BiliError.invalidResponse }
            print("PASS video detail and part list")
            let source = try await api.videoSource(video.bvid, cid: part.cid)
            guard source.url.scheme == "https" else { throw BiliError.invalidResponse }
            print("PASS compatible playback descriptor; quality \(source.qualityText); media not requested")
        } catch { print("VIDEO: \(error.localizedDescription)") }
    }
}
