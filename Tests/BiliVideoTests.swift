import Foundation
import XCTest
@testable import LumaDialCore

final class BiliVideoTests: XCTestCase {
    func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }
    func testSearchTitlesArePlainTextAndCoversAreHTTPS() throws {
        let video = try decode(BiliVideo.self, #"{"bvid":"BV1TV4y1K7Ew","title":"学习 <em class=\"keyword\">SwiftUI</em> &amp; Swift","author":"测试作者","duration":"12:30","pic":"//i0.hdslb.com/test.jpg"}"#)
        XCTAssertEqual(video.title, "学习 SwiftUI & Swift")
        XCTAssertEqual(video.duration, "12:30")
        XCTAssertEqual(video.cover?.absoluteString, "https://i0.hdslb.com/test.jpg")
        XCTAssertNil(BiliVideo.coverURL("file:///tmp/test.jpg"))
    }
    func testDirectVideoLinksAndBVIdentifiers() {
        let bv = "BV1TV4y1K7Ew"
        for raw in [bv, " \(bv) ", "https://www.bilibili.com/video/\(bv)/?p=2", "https://m.bilibili.com/video/\(bv)"] {
            XCTAssertEqual(BiliVideo.identifier(from: raw), bv)
        }
        for raw in ["SwiftUI", "BV123", "https://www.bilibili.com.evil.test/video/\(bv)", "file:///video/\(bv)"] {
            XCTAssertNil(BiliVideo.identifier(from: raw))
        }
    }
    func testSearchPaginationAndEmptyResults() throws {
        let results = try decode(BiliVideoResults.self, #"{"result":[],"numPages":0,"numResults":0}"#)
        XCTAssertTrue(results.result.isEmpty)
        XCTAssertEqual(results.numPages, 0)
        let paged = try decode(BiliVideoResults.self, #"{"result":[],"numPages":12,"numResults":237}"#)
        XCTAssertEqual(paged.numResults, 237)
    }
    func testMultiPartDetailsHaveIndependentIDsAndDurations() throws {
        let detail = try decode(BiliVideoDetail.self, #"{"bvid":"BV1TV4y1K7Ew","title":"课程","owner":{"name":"作者"},"pages":[{"cid":101,"page":1,"part":"第一课","duration":65},{"cid":102,"page":2,"part":"第二课","duration":3661}]}"#)
        XCTAssertEqual(detail.pages.map(\.id), [101, 102])
        XCTAssertEqual(detail.pages.map(\.durationText), ["1:05", "1:01:01"])
    }
    func testMP4DescriptorPreservesSignedURL() throws {
        let info = try decode(BiliVideoPlayInfo.self, #"{"quality":64,"format":"mp4","durl":[{"url":"https://cdn.example/video.mp4?token=a%2Bb&deadline=123"}]}"#)
        let source = try info.source()
        XCTAssertEqual(source.url.absoluteString, "https://cdn.example/video.mp4?token=a%2Bb&deadline=123")
        XCTAssertEqual(source.qualityText, "720P")
    }
    func testHTTPSBackupAndUnsupportedMedia() throws {
        let backup = try decode(BiliVideoPlayInfo.self, #"{"quality":16,"format":"mp4","durl":[{"url":"http://cdn.example/video.mp4","backup_url":["https://backup.example/video.mp4"]}]}"#)
        XCTAssertEqual(try backup.source().url.host, "backup.example")
        for json in [#"{"format":"flv","durl":[{"url":"https://cdn.example/a.flv"}]}"#, #"{"format":"mp4","durl":[]}"#, #"{"format":"mp4","durl":[{"url":"https://cdn.example/1.mp4"},{"url":"https://cdn.example/2.mp4"}]}"#, #"{"format":"mp4","durl":[{"url":"file:///tmp/a.mp4"}]}"#] {
            XCTAssertThrowsError(try decode(BiliVideoPlayInfo.self, json).source())
        }
    }
    func testEmptySearchDoesNotMakeNetworkRequest() async throws {
        let api = BiliAPI()
        let result = try await api.searchVideos("  \n ")
        XCTAssertEqual(result.numResults, 0)
    }
    func testPartSelectionStartsImmediatelyAtFirstAndWrapsLikeChannels() throws {
        let detail = try decode(BiliVideoDetail.self, #"{"bvid":"BV1TV4y1K7Ew","title":"课程","owner":{"name":"作者"},"pages":[{"cid":101,"page":1,"part":"第一课","duration":40},{"cid":102,"page":2,"part":"第二课","duration":40},{"cid":103,"page":3,"part":"第三课","duration":40}]}"#)
        let lineup = try XCTUnwrap(BiliPartLineup(detail.pages))
        XCTAssertEqual(lineup.current.cid, 101)
        XCTAssertEqual(lineup.offset(by: 1).current.cid, 102)
        XCTAssertEqual(lineup.offset(by: -1).current.cid, 103)
        XCTAssertEqual(lineup.offset(by: 10).current.cid, 102)
        XCTAssertEqual(lineup.current.cid, 101, "Browsing a preview must not change the playing part")
        XCTAssertNil(BiliPartLineup([]))
    }
}
