import Foundation
import XCTest
@testable import LumaDialCore

final class PlaylistTests: XCTestCase {
    let a = Subscription(name: "主订阅", url: URL(string: "https://a.example/path/index.m3u?token=abc")!)
    let b = Subscription(name: "备用", url: URL(string: "https://b.example/b.m3u")!)
    func parse(_ input: String, _ source: Subscription? = nil) throws -> [Channel] {
        try Playlist.parse(Data(input.utf8), source: source ?? a)
    }

    func testQuotedMetadataAndRelativeURL() throws {
        let text = "\u{feff}#EXTM3U\r\n#EXTINF:-1 TVG-name='电视台' group-title=\"新闻,纪实\" tvg-logo=\"../logo.png\",新闻, 综合\r\n#EXTVLCOPT:ignored\r\nlive/main.m3u8\r\n"
        let item = try XCTUnwrap(try parse(text).first)
        XCTAssertEqual(item.title, "新闻, 综合")
        XCTAssertEqual(item.group, "新闻,纪实")
        XCTAssertEqual(item.logo?.absoluteString, "https://a.example/logo.png")
        XCTAssertEqual(item.url.absoluteString, "https://a.example/path/live/main.m3u8")
    }

    func testRedirectAndTvgFallback() throws {
        let data = Data("#EXTM3U\n#EXTINF:-1 tvg-name='CCTV 5+',\n#EXTGRP:体育\nbackup.m3u8?token=%2B%3D".utf8)
        let item = try XCTUnwrap(try Playlist.parse(data, source: a, resolvedURL: b.url).first)
        XCTAssertTrue(item.isCCTV)
        XCTAssertEqual(item.title, "CCTV 5+")
        XCTAssertEqual(item.group, "体育")
        XCTAssertEqual(item.url.absoluteString, "https://b.example/backup.m3u8?token=%2B%3D")
    }

    func testRejectInvalid() {
        for sample in ["#EXTM3U\nexpired", "#EXTM3U\n<html>error</html>", "", "#EXTM3U", "not a playlist", "<html>登录</html>", "#EXTM3U\n#EXTINF:-1,local\nfile:///etc/no",
                       "#EXTM3U\n#EXT-X-TARGETDURATION:6", "#EXTM3U\n#EXTINF:-1,no\nudp://@239.1.1.1:9000"] {
            XCTAssertThrowsError(try parse(sample), sample)
        }
        XCTAssertNil(Playlist.webURL("file:///tmp/stream"))
        XCTAssertNil(Playlist.webURL("just text"))
        XCTAssertThrowsError(try Playlist.parse(Data(count: Playlist.maxSize + 1), source: a))
    }

    func testStillMetadataIsIndependentOfLogoAndRoundTrips() throws {
        let text = "#EXTINF:-1 tvg-logo='logo.png' tvg-snapshot='pics/frame.jpg',A\nlive.m3u8"
        let item = try XCTUnwrap(try parse(text).first)
        XCTAssertEqual(item.stillURL?.absoluteString, "https://a.example/path/pics/frame.jpg")
        XCTAssertNotEqual(item.logo, item.stillURL)
        var library = Library()
        try library.save(a, result: Snapshot(channels: [item]))
        XCTAssertEqual(try Playlist.parse(library.export(), source: b).first?.stillURL, item.stillURL)
        let withoutStill = try XCTUnwrap(try parse("#EXTINF:-1,A\nlive.m3u8").first)
        XCTAssertEqual(item.id, withoutStill.id)
        XCTAssertNil(try JSONDecoder().decode(Channel.self, from: JSONEncoder().encode(withoutStill)).stillURL)
    }

    func testHLSVariantAndMediaManifestAreSingleChannels() throws {
        let master = "#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=123\nlow/stream.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=999\nhigh/stream.m3u8"
        let live = "#EXTM3U\n#EXT-X-TARGETDURATION:7\n#EXT-X-MEDIA-SEQUENCE:9\n#EXTINF:6.0,\nseg1.ts\n#EXTINF:6.0,\nseg2.ts"
        for input in [master, live] {
            let result = try parse(input)
            XCTAssertEqual(result.count, 1)
            XCTAssertEqual(result.first?.url, a.url)
            XCTAssertEqual(result.first?.title, a.name)
        }
    }

    func testSameNameAlternativesAndDuplicateLines() throws {
        let item = "#EXTINF:-1,综合\nhttps://a.example/main.m3u8\n"
        let entries = try parse("#EXTM3U\n" + item + item + "#EXTINF:-1,综合\nhttps://a.example/alternative.m3u8")
        XCTAssertEqual(entries.count, 2)
        XCTAssertNotEqual(entries[0].id, entries[1].id)
        XCTAssertEqual(entries[0].id, try parse(item)[0].id)
    }

    func testChannelSwitchUsesVisibleOrderAndWraps() throws {
        let all = try parse("#EXTM3U\n#EXTINF:-1,A\n1.m3u8\n#EXTINF:-1,B\n2.m3u8\n#EXTINF:-1,C\n3.m3u8")
        let backup = try parse("#EXTM3U\n#EXTINF:-1,C\n3.m3u8", b)[0]
        var visible = [all[2], backup, all[0]]
        var lineup = try XCTUnwrap(ChannelLineup(visible, selected: backup))
        let session = lineup.id
        visible.removeAll()
        XCTAssertEqual(lineup.count, 3)
        XCTAssertEqual(lineup.index, 1)
        XCTAssertEqual(lineup.current, backup)
        XCTAssertTrue(lineup.step(.next))
        XCTAssertEqual(lineup.current, all[0])
        lineup.step(.next)
        XCTAssertEqual(lineup.current, all[2])
        lineup.step(.previous)
        XCTAssertEqual(lineup.current, all[0])
        XCTAssertEqual(lineup.id, session)
    }

    func testBuiltInCollectionsMergeAndKeepOtherSourcesSeparate() throws {
        let central = TestList.central.source()
        let satellite = TestList.satellite.source()
        var library = Library()
        for source in [satellite, a, central] {
            let channel = try parse("#EXTM3U\n#EXTINF:-1,\(source.name)\nhttps://example.org/\(source.id).m3u8", source)
            try library.save(source, result: Snapshot(channels: channel))
        }
        let collections = library.liveCollections
        XCTAssertEqual(collections.count, 2)
        XCTAssertEqual(collections[0].name, "央视与卫视")
        XCTAssertEqual(collections[0].channels.map(\.sourceID), [central.id, satellite.id])
        XCTAssertEqual(collections[1].sourceIDs, [a.id])
        let lineup = try XCTUnwrap(ChannelLineup(collections[0].channels, selected: collections[0].channels[0]))
        XCTAssertEqual(lineup.offset(by: 1).current.sourceID, satellite.id)
        library.settings.sources[0].enabled = false
        let remaining = try XCTUnwrap(library.liveCollections.first { $0.id == collections[0].id })
        XCTAssertEqual(remaining.channels.map(\.sourceID), [central.id])
        library.remove(central)
        XCTAssertEqual(library.liveCollections.count, 1)
        XCTAssertEqual(library.liveCollections[0].sourceIDs, [a.id])
    }

    func testNoChannelSwitchForSingleOrMissingChannel() throws {
        let all = try parse("#EXTM3U\n#EXTINF:-1,A\n1.m3u8\n#EXTINF:-1,B\n2.m3u8")
        XCTAssertNil(ChannelLineup([], selected: all[0]))
        XCTAssertNil(ChannelLineup([all[0]], selected: all[1]))
        var single = try XCTUnwrap(ChannelLineup([all[0]], selected: all[0]))
        XCTAssertEqual(single.offset(by: 5).current, all[0])
        XCTAssertFalse(single.step(.previous))
        XCTAssertFalse(single.step(.next))
        XCTAssertEqual(single.current, all[0])
    }

    func testPreviewDoesNotChangeThePlayingChannel() throws {
        let all = try parse("#EXTM3U\n#EXTINF:-1,A\n1.m3u8\n#EXTINF:-1,B\n2.m3u8\n#EXTINF:-1,C\n3.m3u8")
        let playing = try XCTUnwrap(ChannelLineup(all, selected: all[0]))
        XCTAssertEqual(playing.offset(by: -1).current, all[2])
        XCTAssertEqual(playing.offset(by: 1).current, all[1])
        XCTAssertEqual(playing.current, all[0])
    }

    func testDragTracksFractionalPositionsAndIgnoresDownWhileHidden() {
        var slide = ChannelSlide()
        slide.drag(CGSize(width: 2, height: 0), pitch: 200, at: 0)
        slide.drag(CGSize(width: -70, height: 120), pitch: 200, at: 0)
        XCTAssertFalse(slide.isVisible)
        slide.release(velocity: 0, pitch: 200, at: 0)
        for x in [-10.0, -52, -96, -340, -340, -105, 80, 0] {
            slide.drag(CGSize(width: x, height: 0), pitch: 200, at: 0)
            XCTAssertEqual(slide.position(at: 0) * 200, -x, accuracy: 0.001)
        }
        slide.release(velocity: 0, pitch: 200, at: 0)
        XCTAssertFalse(slide.isGliding)
        XCTAssertEqual(slide.nearest(at: 1), 0)
    }

    func testInertiaUsesReleaseVelocityAndDeceleratesToWholeCards() {
        var slow = ChannelSlide()
        slow.drag(CGSize(width: -120, height: 0), pitch: 200, at: 0)
        var fast = slow
        slow.release(velocity: 0, pitch: 200, at: 0)
        fast.release(velocity: -2000, pitch: 200, at: 0)
        XCTAssertEqual(slow.nearest(at: 1), 1)
        XCTAssertEqual(fast.nearest(at: 1), 1)
        XCTAssertTrue(fast.finished(at: 0.38))
        XCTAssertEqual(fast.position(at: 0), 0.6, accuracy: 0.0001)
        let frames = (0...90).map { fast.position(at: Double($0) / 90) }
        for (from, to) in zip(frames, frames.dropFirst()) {
            XCTAssertGreaterThanOrEqual(to, from - 0.000001)
        }
        XCTAssertGreaterThan(frames[10] - frames[0], frames[55] - frames[45])
        XCTAssertEqual(fast.position(at: 2), CGFloat(fast.nearest(at: 2)))
        fast.finish(at: 2)
        XCTAssertFalse(fast.isGliding)
        XCTAssertEqual(fast.position(at: 3), frames.last)
    }

    func testSwipeUpShowsCurrentAndSettledSelectionSurvivesUntilConfirmation() throws {
        let all = try parse("#EXTM3U\n#EXTINF:-1,A\n1.m3u8\n#EXTINF:-1,B\n2.m3u8\n#EXTINF:-1,C\n3.m3u8")
        let playing = try XCTUnwrap(ChannelLineup(all, selected: all[1]))
        var slide = ChannelSlide()
        slide.drag(CGSize(width: 4, height: -10), pitch: 450, at: 0)
        XCTAssertFalse(slide.isVisible)
        slide.drag(CGSize(width: 4, height: -85), pitch: 450, at: 0.1)
        slide.drag(CGSize(width: -300, height: -100), pitch: 450, at: 0.2)
        slide.release(velocity: -3000, pitch: 450, at: 0.2)
        XCTAssertTrue(slide.isVisible)
        XCTAssertFalse(slide.isDragging)
        XCTAssertEqual(slide.nearest(at: 1), 0)
        slide.drag(CGSize(width: -370, height: 20), pitch: 450, at: 1)
        slide.release(velocity: -1200, pitch: 450, at: 1.2)
        slide.finish(at: 2)
        XCTAssertFalse(slide.isGliding)
        slide.drag(CGSize(width: -5, height: -120), pitch: 450, at: 3)
        slide.release(velocity: 0, pitch: 450, at: 3.1)
        XCTAssertTrue(slide.isVisible)
        XCTAssertEqual(playing.current, all[1])
        XCTAssertEqual(playing.offset(by: slide.nearest(at: 30)).current, all[2])
    }

    func testDownSwipeCancelsGlideAndIgnoresDriftUntilLift() {
        var slide = ChannelSlide()
        slide.step(2, at: 0)
        slide.drag(CGSize(width: 4, height: 85), pitch: 450, at: 0.1)
        XCTAssertFalse(slide.isVisible)
        XCTAssertFalse(slide.isGliding)
        slide.drag(CGSize(width: 200, height: 100), pitch: 450, at: 0.2)
        slide.release(velocity: 2000, pitch: 450, at: 0.2)
        XCTAssertFalse(slide.isVisible)
        XCTAssertEqual(slide.nearest(at: 1), 0)
        slide.drag(CGSize(width: -220, height: 13), pitch: 450, at: 1.1)
        slide.drag(CGSize(width: -220, height: 320), pitch: 450, at: 1.2)
        XCTAssertTrue(slide.isVisible)
        slide.release(velocity: 0, pitch: 450, at: 1.3)
        XCTAssertEqual(slide.nearest(at: 2), 1)
    }

    func testShortFlicksCannotSkipCardsAndLongDragsStillCoast() {
        func destination(_ distance: CGFloat, _ velocity: CGFloat) -> Int {
            var slide = ChannelSlide()
            slide.step(4, at: 0, reduceMotion: true)
            slide.drag(CGSize(width: -distance, height: 0), pitch: 200, at: 1)
            slide.release(velocity: -velocity, pitch: 200, at: 1)
            return slide.nearest(at: 1.4) - 4
        }
        for sign: CGFloat in [-1, 1] {
            XCTAssertEqual(destination(21 * sign, 9000 * sign), 0)
            for distance: CGFloat in [70, 120, 200, 245, 295] {
                XCTAssertEqual(destination(distance * sign, 9000 * sign), Int(sign))
            }
            XCTAssertEqual(destination(604 * sign, 0), 3 * Int(sign))
            XCTAssertEqual(destination(604 * sign, 9000 * sign), 4 * Int(sign))
        }
    }

    func testInterruptFlingInPlaceReverseAndReduceMotion() {
        var slide = ChannelSlide()
        slide.drag(CGSize(width: -120, height: 3), pitch: 200, at: 0)
        slide.release(velocity: -2000, pitch: 200, at: 0)
        let caught = slide.position(at: 0.1)
        slide.drag(CGSize(width: 36, height: 1), pitch: 200, at: 0.1)
        XCTAssertFalse(slide.isGliding)
        XCTAssertEqual(slide.position(at: 0.2), caught - 0.18, accuracy: 0.001)
        slide.release(velocity: 2000, pitch: 200, at: 0.2)
        XCTAssertEqual(slide.position(at: 1.2), 0)
        slide.step(1, at: 2)
        let first = slide.nearest(at: 3)
        slide.step(1, at: 2.03)
        XCTAssertEqual(slide.nearest(at: 3), first + 1)
        slide.drag(CGSize(width: -200, height: 0), pitch: 200, at: 3)
        slide.release(velocity: -2400, pitch: 200, at: 3, reduceMotion: true)
        XCTAssertFalse(slide.isGliding)
        XCTAssertEqual(slide.nearest(at: 3), first + 2)
    }

    func testMultipleSourcesRoundTripAndToggle() throws {
        var library = Library()
        let text = "#EXTM3U\n#EXTINF:-1 group-title=\"央视\" tvg-logo=\"/logo.png\",CCTV-1\nhttps://test.example/live.m3u8?id=1"
        for source in [a, b] { try library.save(source, result: Snapshot(channels: try parse(text, source))) }
        XCTAssertEqual(library.channels.count, 2)
        let first = library.channels[0], backup = library.channels[1]
        XCTAssertNotEqual(first.id, backup.id)
        XCTAssertThrowsError(try library.settings.validate(Subscription(name: "第三个", url: a.url)))
        let merged = try Playlist.parse(library.export(), source: a)
        XCTAssertEqual(merged.count, 1) // exact same title and URL in one import are duplicates
        let manifest = String(decoding: library.export(), as: UTF8.self)
        XCTAssertTrue(manifest.contains("主订阅 · 央视"))
        XCTAssertTrue(manifest.contains("备用 · 央视"))
        XCTAssertFalse(manifest.contains("token=abc"))
        library.settings.favorites = [first.id, backup.id]
        library.settings.sources[0].enabled = false
        XCTAssertEqual(library.channels, [backup])
        XCTAssertFalse(String(decoding: library.export(), as: UTF8.self).contains("主订阅"))
        library.remove(b)
        XCTAssertEqual(library.channels.count, 0)
        XCTAssertEqual(library.settings.favorites, [first.id])
        library.settings.sources[0].enabled = true
        XCTAssertEqual(library.channels, [first])
    }

    func testRenewedStreamPreservesFavorite() throws {
        var library = Library()
        for token in [1, 2] {
            let result = try parse("#EXTINF:-1,本地台\nhttps://a.example/live?token=\(token)")
            try library.save(a, result: Snapshot(channels: result))
            if token == 1 { library.settings.favorites.insert(result[0].id) }
            XCTAssertEqual(library.settings.favorites, [result[0].id])
        }
        let encoded = try JSONEncoder().encode(library.settings)
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: encoded), library.settings)
    }

    func testBareURLsAndUtf16() throws {
        let text = "https://cdn.example/a.m3u8\nhttp://cdn.example/b.m3u8"
        XCTAssertEqual(try parse(text).map(\.title), ["a", "b"])
        let data = try XCTUnwrap(text.data(using: .utf16))
        XCTAssertEqual(try Playlist.parse(data, source: a).count, 2)
    }

    func testOptionalBundledListsUseSeparateGroups() throws {
        var library = Library()
        for list in TestList.allCases {
            let subscription = list.source()
            let name = list == .central ? "CCTV-1" : "示例地方台"
            let channels = try parse("#EXTM3U\n#EXTINF:-1,\(name)\nhttps://example.org/\(list.rawValue).m3u8", subscription)
            XCTAssertEqual(subscription.testList, list)
            XCTAssertEqual(channels.count, 1)
            XCTAssertEqual(channels.first?.isCCTV, list == .central)
            try library.save(subscription, result: Snapshot(channels: channels))
        }
        XCTAssertEqual(Set(library.channels.map(\.url)).count, library.channels.count)
        let saved = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(library.settings))
        XCTAssertEqual(saved.sources.compactMap(\.testList), TestList.allCases)
        library.remove(saved.sources[0])
        XCTAssertTrue(library.channels.allSatisfy { !$0.isCCTV })
        XCTAssertTrue(library.settings.sources.count == 1)
    }
}
