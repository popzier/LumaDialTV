import SwiftUI
import AVKit

@main
struct Integration {
    @MainActor static func main() async throws {
        let root = URL(string: CommandLine.arguments[1])!
        let a = Subscription(name: "测试源 A", url: root.appendingPathComponent("first.m3u"))
        let b = Subscription(name: "测试源 B", url: root.appendingPathComponent("second.m3u8"))
        defer { Storage.cleanUp() }
        let store = Store()
        let mislabeled = try await Loader.fetch(Subscription(name: "列表", url: root.appendingPathComponent("mislabeled.html")))
        precondition(mislabeled.channels.count == 2)
        do {
            _ = try await Loader.fetch(Subscription(name: "网页", url: root.appendingPathComponent("webpage.html")))
            preconditionFailure("A web page must not become a subscription")
        } catch SourceError.invalidList {}
        print("PASS accepted mislabeled M3U, rejected HTML page")
        try await store.save(a)
        try await store.save(b)
        precondition(store.library.channels.count == 3)
        let first = store.library.channels[0]
        store.star(first)
        precondition(store.library.settings.favorites.count == 1)
        try await Task.sleep(for: .milliseconds(250))
        let restored = Store()
        precondition(restored.library.settings == store.library.settings && restored.library.channels == store.library.channels)
        print("PASS import, cache and favorites")
        try FileManager.default.removeItem(atPath: CommandLine.arguments[2] + "/first.m3u")
        await store.refreshAll()
        precondition(store.errors[a.id] != nil && store.errors[b.id] == nil && store.library.channels.count == 3)
        print("PASS concurrent refresh, 404 keeps cached channels")
        store.share.start(store.library, loopback: true)
        defer { store.share.stop() }
        for _ in 0..<50 where store.share.starting { try await Task.sleep(for: .milliseconds(100)) }
        guard let address = store.share.address, let url = URL(string: address) else {
            print(store.share.error ?? "Missing address")
            throw SourceError.offline
        }
        let subscription = Subscription(name: "合并", url: url)
        let merged = try await Loader.fetch(subscription)
        precondition(merged.channels.count == 3 && merged.channels[0].group.hasPrefix(a.name))
        let (_, wrong) = try await URLSession.shared.data(from: url.deletingLastPathComponent().appendingPathComponent("wrong.m3u"))
        precondition((wrong as? HTTPURLResponse)?.statusCode == 404)
        store.toggle(a.id)
        let smaller = try await Loader.fetch(subscription)
        precondition(smaller.channels.count == 1)
        print("PASS local M3U, private path and live update on disable")
        let item = AVPlayerItem(url: smaller.channels[0].url)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
        item.add(output)
        let player = AVPlayer(playerItem: item)
        let layer = AVPlayerLayer(player: player)
        defer { layer.player = nil }
        player.isMuted = true
        guard await Playback.start(player, item: item) else { throw SourceError.offline }
        var decodedVideo = false
        for _ in 0..<80 {
            let time = player.currentTime()
            if time.seconds > 0.2, output.hasNewPixelBuffer(forItemTime: time),
               output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) != nil {
                decodedVideo = true
                break
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        guard decodedVideo else { throw SourceError.invalidList }
        print("PASS AVPlayer decoded local HLS")
        var lineup = ChannelLineup(merged.channels, selected: merged.channels[2])!
        for direction in [ChannelLineup.Direction.next, .next, .previous] {
            lineup.step(direction)
            let replacement = AVPlayerItem(url: lineup.current.url)
            player.replaceCurrentItem(with: replacement)
            guard await Playback.start(player, item: replacement) else { throw SourceError.offline }
            precondition(player.currentItem === replacement)
        }
        precondition(lineup.current == merged.channels[0])
        let offline = AVPlayerItem(url: root.appendingPathComponent("missing.m3u8"))
        player.replaceCurrentItem(with: offline)
        let playedOffline = await Playback.start(player, item: offline)
        precondition(!playedOffline)
        lineup.step(.next)
        let recovery = AVPlayerItem(url: lineup.current.url)
        player.replaceCurrentItem(with: recovery)
        guard await Playback.start(player, item: recovery) else { throw SourceError.offline }
        await ChannelStills.shared.capture(lineup.current, player: player, item: recovery)
        guard let frame = ChannelStills.shared.watched[lineup.current.id] else { throw SourceError.invalidList }
        precondition(frame.width == 480 && frame.height == 270)
        precondition(player.currentItem === recovery && player.timeControlStatus == .playing)
        precondition(recovery.outputs.isEmpty && ChannelStills.shared.watched.count == 1)
        await ChannelStills.shared.capture(lineup.offset(by: 1).current, player: player, item: offline)
        precondition(ChannelStills.shared.watched.count == 1)
        player.pause()
        print("PASS AVPlayer switched HLS items, wrapped and recovered from a 404")
        print("PASS static thumbnail from foreground HLS, output removed, stale item ignored")
        store.remove(b)
        precondition(store.share.address == nil && store.library.channels.isEmpty)
        print("PASS removal and auto-stop")
    }
}
