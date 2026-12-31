import AVFoundation
import CoreImage
import ImageIO
import SwiftUI

// Only trust the bundle's playlist when resolving local file names. Imported
// stations with the same title but a different stream must not inherit its art.
private actor BundledStills {
    static let shared = BundledStills()
    private let cache = NSCache<NSURL, CGImage>()
    private lazy var files: [URL: URL] = {
        var files = [URL: URL]()
        for list in TestList.available {
            guard let channels = try? list.snapshot(for: list.source()).channels else { continue }
            for channel in channels {
                files[channel.url] = Bundle.main.url(forResource: channel.title, withExtension: "jpg",
                                                     subdirectory: "Snapshots")
            }
        }
        return files
    }()

    func image(for url: URL) -> CGImage? {
        if let image = cache.object(forKey: url as NSURL) { return image }
        guard let file = files[url], let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 480,
                                        kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

private actor FrameRenderer {
    static let shared = FrameRenderer()
    private lazy var context = CIContext(options: [.cacheIntermediates: false])

    func thumbnail(_ frame: CIImage) -> CGImage? {
        let scale = min(1, 480 / max(frame.extent.width, frame.extent.height))
        let small = frame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(small, from: small.extent.integral)
    }
}

@Observable @MainActor
final class ChannelStills {
    static let shared = ChannelStills()
    private(set) var watched = [String: CGImage]()
    private var order = [String]()

    // Sample the foreground item once per tune. Never open another media URL.
    func capture(_ channel: Channel, player: AVPlayer, item: AVPlayerItem) async {
        guard !Task.isCancelled, player.currentItem === item, !player.isOutputObscuredDueToInsufficientExternalProtection else { return }
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: nil)
        item.add(output)
        defer { item.remove(output) }
        for _ in 0..<20 {
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            guard player.currentItem === item, item.status == .readyToPlay else { return }
            let time = player.currentTime()
            guard player.timeControlStatus == .playing, output.hasNewPixelBuffer(forItemTime: time),
                  let pixel = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) else { continue }
            let image = await FrameRenderer.shared.thumbnail(CIImage(cvPixelBuffer: pixel))
            guard let image, !Task.isCancelled, player.currentItem === item else { return }
            order.removeAll { $0 == channel.id }
            order.append(channel.id)
            if order.count > 48 { watched.removeValue(forKey: order.removeFirst()) }
            watched[channel.id] = image
            return
        }
    }
}

struct ChannelStill: View {
    let channel: Channel
    @State private var bundled: CGImage?

    var body: some View {
        GeometryReader { size in
            Group {
                if let image = ChannelStills.shared.watched[channel.id] ?? bundled {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                } else if let url = channel.stillURL, url != channel.url {
                    AsyncImage(url: url) { phase in
                        phase.image?.resizable().scaledToFill()
                    }
                }
            }
            .frame(width: size.size.width, height: size.size.height)
            .clipped()
        }
        .id(channel.id)
        .task(id: channel.id) {
            bundled = nil
            let image = await BundledStills.shared.image(for: channel.url)
            if !Task.isCancelled { bundled = image }
        }
        .accessibilityHidden(true)
    }
}
