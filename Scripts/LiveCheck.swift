import AVFoundation
import Foundation

// Run manually with local playlists. Discard the frames after checking playback.
@main
enum LiveCheck {
    @MainActor static func main() async throws {
        let duration = 20.0
        var entries: [Channel] = []
        guard CommandLine.arguments.count > 1 else {
            print("Usage: Scripts/check-live.sh /path/to/private.m3u")
            exit(2)
        }
        for path in CommandLine.arguments.dropFirst() {
            let file = URL(fileURLWithPath: path)
            let subscription = Subscription(name: "本地列表", url: file)
            entries += try Playlist.parse(Data(contentsOf: file), source: subscription)
        }
        print("频道\t分辨率\t首帧秒\t播放秒\t最大取样间隔秒\t卡顿次数\t结果")
        var passed = true
        for start in stride(from: 0, to: entries.count, by: 3) {
            await withTaskGroup(of: Bool.self) { group in
                for item in entries[start...].prefix(3) {
                    group.addTask { await inspect(item, duration: duration) }
                }
                for await ok in group { if !ok { passed = false } }
            }
        }
        if !passed { exit(1) }
    }

    @MainActor static func inspect(_ channel: Channel, duration: Double) async -> Bool {
        if channel.title.hasPrefix("CCTV-15 ") {
            // Check the playlist only. Do not start a media session for the music channel.
            let source = Subscription(name: channel.title, url: channel.url)
            let list = try? await Loader.fetch(source)
            let valid = list?.channels.count == 1 && list?.channels.first?.url == channel.url
            print("\(channel.title)\t—\t—\t—\t—\t—\t\(valid ? "仅验证清单" : "清单无效")")
            return valid
        }
        let item = AVPlayerItem(url: channel.url)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
        item.add(output)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        let layer = AVPlayerLayer(player: player)
        defer { player.pause(); layer.player = nil; player.replaceCurrentItem(with: nil) }
        let start = ProcessInfo.processInfo.systemUptime
        guard await Playback.start(player, item: item) else {
            print("\(channel.title)\t—\t—\t0\t—\t—\t启动失败")
            return false
        }
        var first: Double?
        var last: Double?
        var gap = 0.0
        var resolution = "—"
        var firstTime: Double?
        var lastTime = 0.0
        while !Task.isCancelled && item.status != .failed {
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            if elapsed > (first ?? 0) + duration + 12 { break }
            let time = player.currentTime()
            if time.seconds.isFinite, output.hasNewPixelBuffer(forItemTime: time),
               let frame = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
                if first == nil {
                    first = elapsed
                    firstTime = time.seconds
                    resolution = "\(CVPixelBufferGetWidth(frame))×\(CVPixelBufferGetHeight(frame))"
                }
                if let last { gap = max(gap, elapsed - last) }
                last = elapsed
                lastTime = time.seconds
                if elapsed - (first ?? elapsed) >= duration { break }
            }
            try? await Task.sleep(for: .milliseconds(120))
        }
        let progress = lastTime - (firstTime ?? 0)
        let stalls = item.accessLog()?.events.reduce(0) { $0 + $1.numberOfStalls } ?? 0
        let success = progress > duration - 1 && gap < 1 && stalls == 0
        let metrics = String(format: "%.2f\t%.2f\t%.2f\t%d", first ?? -1, progress, gap, stalls)
        print("\(channel.title)\t\(resolution)\t\(metrics)\t\(success ? "通过" : "需复测")")
        fflush(stdout)
        return success
    }
}
