import Foundation
import XCTest
@testable import LumaDialCore

final class BilibiliTests: XCTestCase {
    func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }
    func testRoomNumberAndOfficialLinks() throws {
        XCTAssertEqual(try BiliRoom.number(from: " 12345 "), 12345)
        XCTAssertEqual(try BiliRoom.number(from: "https://live.bilibili.com/12345?from=search"), 12345)
        for value in ["0", "-1", "abc", "https://live.bilibili.com.evil.test/123", "https://b23.tv/abc", "123/456", "１２３"] {
            XCTAssertThrowsError(try BiliRoom.number(from: value), value)
        }
    }
    func testExpiredLoginIsReportedBeforeDecodingUser() throws {
        let response = try decode(BiliEnvelope<BiliUser>.self, #"{"code":-101,"message":"账号未登录","data":{"isLogin":false}}"#)
        XCTAssertThrowsError(try response.value()) { error in
            guard case BiliError.service(-101, _) = error else { return XCTFail("Expected an expired account") }
        }
    }
    func testQRCodeStates() throws {
        let states: [(Int, BiliPoll.State)] = [(86101, .waiting), (86090, .scanned), (0, .confirmed), (86038, .expired), (-1, .failed)]
        for (code, expected) in states {
            let poll = try decode(BiliPoll.self, "{\"code\":\(code),\"message\":\"status\"}")
            XCTAssertEqual(poll.state, expected)
        }
    }
    func testRecommendationAndFollowingRoomShapes() throws {
        let recommendation = try decode(BiliRoom.self, #"{"roomid":123,"title":"测试直播","uname":"测试主播"}"#)
        XCTAssertTrue(recommendation.live)
        XCTAssertEqual(recommendation.owner, "测试主播")
        let offline = try decode(BiliRoom.self, #"{"room_id":124,"title":"测试直播","live_status":0}"#)
        XCTAssertFalse(offline.live)
        XCTAssertEqual(offline.id, 124)
    }
    func testLiveSearchRoomsPaginationAndHighlights() throws {
        let response = try decode(BiliEnvelope<BiliLiveResults>.self, #"{"code":0,"data":{"numPages":3,"numResults":81,"result":[{"roomid":123,"title":"一起<em>游戏</em>&amp;聊天","uname":"<em>主播</em>","live_status":1}]}}"#).value()
        XCTAssertEqual(response.numPages, 3)
        XCTAssertEqual(response.numResults, 81)
        XCTAssertEqual(response.result.first?.title, "一起游戏&聊天")
        XCTAssertEqual(response.result.first?.owner, "主播")
        XCTAssertTrue(response.result.first?.live == true)
    }
    func testBlankLiveSearchDoesNotMakeRequest() async throws {
        let response = try await BiliAPI().searchLiveRooms("  \n ")
        XCTAssertTrue(response.result.isEmpty)
        XCTAssertEqual(response.numResults, 0)
    }
    func testOnlyHTTPSHLSAVCIsSelectedAndQueryIsPreserved() throws {
        let data = #"{"live_status":1,"playurl_info":{"playurl":{"stream":[{"protocol_name":"http_stream","format":[{"format_name":"flv","codec":[{"codec_name":"avc","base_url":"/live.flv","url_info":[{"host":"https://cdn.example","extra":"?token=flv"}]}]}]},{"protocol_name":"http_hls","format":[{"format_name":"ts","codec":[{"codec_name":"avc","base_url":"/live/index.m3u8","url_info":[{"host":"https://cdn.example","extra":"?token=a%2Bb&expires=123"}]}]}]}]}}}"#
        let info = try decode(BiliPlayInfo.self, data)
        XCTAssertEqual(try info.hlsURL().absoluteString, "https://cdn.example/live/index.m3u8?token=a%2Bb&expires=123")
    }
    func testOfflineRestrictedAndUnsupportedRooms() throws {
        for text in [#"{"live_status":0}"#, #"{"live_status":1,"encrypted":true,"pwd_verified":false}"#, #"{"live_status":1,"is_locked":true}"#, #"{"live_status":1,"playurl_info":null}"#] {
            XCTAssertThrowsError(try decode(BiliPlayInfo.self, text).hlsURL())
        }
    }
    func testAPIRejectsUnexpectedHost() async {
        do {
            let _: BiliUser = try await BiliAPI().get("evil.example", "/api")
            XCTFail("Unexpected host accepted")
        } catch { XCTAssertTrue(error is BiliError) }
    }
}
