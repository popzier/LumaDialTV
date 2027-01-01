import Foundation

struct Settings: Codable, Equatable {
    var sources: [Subscription] = []
    var favorites: Set<String> = []
    var shareKey = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()

    func validate(_ source: Subscription) throws {
        guard !sources.contains(where: { $0.url == source.url && $0.id != source.id }) else {
            throw SourceError.duplicate
        }
    }
}

struct Snapshot: Codable {
    let channels: [Channel]
    var updated = Date()
}

/// Keep the visible order and filters stable while subscriptions refresh.
struct ChannelLineup: Identifiable {
    enum Direction { case next, previous }

    let id = UUID()
    private let channels: [Channel]
    private(set) var index: Int

    init?(_ channels: [Channel], selected: Channel) {
        guard let index = channels.firstIndex(where: { $0.id == selected.id }) else { return nil }
        self.channels = channels
        self.index = index
    }

    var current: Channel { channels[index] }
    var count: Int { channels.count }

    func offset(by amount: Int) -> ChannelLineup {
        var shifted = self
        shifted.index = (index + amount % count + count) % count
        return shifted
    }

    @discardableResult
    mutating func step(_ direction: Direction) -> Bool {
        guard count > 1 else { return false }
        self = offset(by: direction == .next ? 1 : -1)
        return true
    }
}

/// A continuous position in card widths. Only the lookup into the lineup wraps;
/// the visible cards travel in the same direction across the end of the list.
struct ChannelSlide {
    private struct Glide {
        let start: CGFloat
        let target: Int
        let startTime: TimeInterval
        let duration: TimeInterval
        let slope: CGFloat
        let fromButton: Bool

        func position(at time: TimeInterval) -> CGFloat {
            let t = CGFloat(min(1, max(0, (time - startTime) / duration)))
            // Cubic Hermite interpolation keeps release velocity and comes to rest at the card.
            let progress = t * t * (3 - 2 * t) + slope * t * (1 - t) * (1 - t)
            return start + (CGFloat(target) - start) * progress
        }
    }

    private var resting: CGFloat = 0
    private var dragOrigin: CGFloat?
    private var verticalSwipe = false
    private var glide: Glide?
    private(set) var isVisible = false
    var isGliding: Bool { glide != nil }
    var isDragging: Bool { dragOrigin != nil || verticalSwipe }

    func position(at time: TimeInterval) -> CGFloat {
        glide?.position(at: time) ?? resting
    }

    func nearest(at time: TimeInterval) -> Int {
        Int(position(at: time).rounded())
    }

    mutating func drag(_ translation: CGSize, pitch: CGFloat, at time: TimeInterval) {
        guard pitch > 0, !verticalSwipe else { return }
        if dragOrigin == nil {
            if abs(translation.height) > max(pitch * 0.12, abs(translation.width) * 1.25) {
                // Up reveals the strip without moving the selection. Lock the
                // axis until lift-off so sideways drift can't change channels.
                if translation.height < 0 { isVisible = true }
                else { self = ChannelSlide() }
                verticalSwipe = true
                return
            }
            guard abs(translation.width) > max(5, pitch * 0.035, abs(translation.height) * 1.2) else { return }
            // Catch a moving strip at its visible position, never at the projected endpoint.
            dragOrigin = position(at: time)
            glide = nil
            isVisible = true
        }
        guard let dragOrigin else { return }
        resting = dragOrigin - translation.width / pitch
    }

    mutating func release(velocity: CGFloat, pitch: CGFloat, at time: TimeInterval, reduceMotion: Bool = false) {
        verticalSwipe = false
        guard let origin = dragOrigin, pitch > 0 else { return }
        dragOrigin = nil
        let moved = resting - origin
        // The clickpad sometimes reports a sharp velocity spike at lift-off.
        // Limit the projection by actual travel as well as by release speed.
        let speed = reduceMotion ? 0 : min(9, max(-9, -velocity / pitch))
        let limit = abs(moved) * 1.6
        let travel = min(limit, max(-limit, speed * (0.045 + 0.005 * abs(speed))))
        var target = Int((resting + travel).rounded())
        if abs(moved) < 1.5 {
            let base = Int(origin.rounded())
            target = min(base + 1, max(base - 1, target))
        }
        if target == Int(origin.rounded()), abs(moved) >= 0.32, abs(moved) < 1, moved * speed >= 0 {
            target += moved > 0 ? 1 : -1
        }
        settle(on: target, velocity: speed, time: time, button: false, reduceMotion: reduceMotion)
    }

    mutating func step(_ count: Int, at time: TimeInterval, reduceMotion: Bool = false) {
        let base = glide.flatMap { $0.fromButton ? $0.target : nil } ?? nearest(at: time)
        resting = position(at: time)
        isVisible = true
        dragOrigin = nil
        settle(on: base + count, velocity: 0, time: time, button: true, reduceMotion: reduceMotion)
    }

    private mutating func settle(on target: Int, velocity: CGFloat, time: TimeInterval,
                                 button: Bool, reduceMotion: Bool) {
        let delta = CGFloat(target) - resting
        guard abs(delta) > 0.001, !reduceMotion else {
            resting = CGFloat(target)
            glide = nil
            return
        }
        let duration = button ? 0.20 : min(0.38, 0.15 + Double(abs(delta)) * 0.16)
        // Limiting the slope to [0, 3] avoids overshooting or drifting backwards.
        let slope = min(3, max(0, velocity * CGFloat(duration) / delta))
        glide = Glide(start: resting, target: target, startTime: time, duration: duration,
                      slope: slope, fromButton: button)
    }

    func finished(at time: TimeInterval) -> Bool {
        guard let glide else { return false }
        return time >= glide.startTime + glide.duration
    }

    mutating func finish(at time: TimeInterval) {
        guard let glide, finished(at: time) else { return }
        resting = CGFloat(glide.target)
        self.glide = nil
    }
}

struct Library {
    var settings = Settings()
    var snapshots: [UUID: Snapshot] = [:]

    var active: [Subscription] { settings.sources.filter(\.enabled) }

    var channels: [Channel] {
        active.flatMap { snapshots[$0.id]?.channels ?? [] }
    }

    mutating func save(_ source: Subscription, result: Snapshot) throws {
        try settings.validate(source)
        if let index = settings.sources.firstIndex(where: { $0.id == source.id }) {
            settings.sources[index] = source
        } else {
            settings.sources.append(source)
        }
        if let previous = snapshots[source.id] {
            // Signed stream URLs may rotate. Transfer a favorite only for an unambiguous match.
            let previousStars = previous.channels.filter { settings.favorites.contains($0.id) }
            let keys = Set(result.channels.map(\.id))
            for old in previousStars where !keys.contains(old.id) {
                let matches = result.channels.filter { $0.title == old.title && $0.group == old.group }
                settings.favorites.remove(old.id)
                if matches.count == 1 { settings.favorites.insert(matches[0].id) }
            }
        }
        snapshots[source.id] = result
    }

    mutating func remove(_ source: Subscription) {
        settings.sources.removeAll { $0.id == source.id }
        if let old = snapshots.removeValue(forKey: source.id) {
            settings.favorites.subtract(old.channels.map(\.id))
        }
    }

    func export() -> Data {
        func clean(_ value: String) -> String {
            value.components(separatedBy: .newlines).joined(separator: " ")
                .replacingOccurrences(of: "\"", with: "’")
        }
        var text = "#EXTM3U\n"
        for source in active {
            for channel in snapshots[source.id]?.channels ?? [] {
                let group = clean(source.name) + " · " + clean(channel.group)
                let logo = channel.logo.map { " tvg-logo=\"\(clean($0.absoluteString))\"" } ?? ""
                let still = channel.stillURL.map { " tvg-snapshot=\"\(clean($0.absoluteString))\"" } ?? ""
                text += "#EXTINF:-1 group-title=\"\(group)\"\(logo)\(still),\(clean(channel.title))\n"
                text += channel.url.absoluteString + "\n"
            }
        }
        return Data(text.utf8)
    }
}

struct LiveCollection: Identifiable {
    let id: String
    let name: String
    let sourceIDs: Set<UUID>
    let channels: [Channel]
}

extension Library {
    var liveCollections: [LiveCollection] {
        let bundled = TestList.allCases.flatMap { list in active.filter { $0.testList == list } }
        let bundledIDs = Set(bundled.map(\.id))
        let merged = LiveCollection(id: "central-and-satellite", name: "央视与卫视",
                                    sourceIDs: bundledIDs,
                                    channels: bundled.flatMap { snapshots[$0.id]?.channels ?? [] })
        var result: [LiveCollection] = []
        for source in active {
            if bundledIDs.contains(source.id) {
                if !result.contains(where: { $0.id == merged.id }) { result.append(merged) }
            } else {
                result.append(LiveCollection(id: source.id.uuidString, name: source.name,
                                             sourceIDs: [source.id], channels: snapshots[source.id]?.channels ?? []))
            }
        }
        return result
    }
}

extension Channel {
    var isCCTV: Bool {
        let key = title.uppercased().replacingOccurrences(of: " ", with: "")
        return key.hasPrefix("CCTV") || key.hasPrefix("央视") || key.hasPrefix("中央")
            || key.hasPrefix("CGTN") || group.contains("央视") || group.uppercased().contains("CCTV")
    }
}

enum TestList: String, CaseIterable {
    case central = "CCTV"
    case satellite = "Satellite"

    var name: String { self == .central ? "央视" : "卫视" }
    var url: URL { URL(string: "lumadial://library/" + rawValue)! }
    var resource: URL? { Bundle.main.url(forResource: rawValue, withExtension: "m3u") }

    static var available: [TestList] { allCases.filter { $0.resource != nil } }

    func source() -> Subscription { Subscription(name: name, url: url) }

    func snapshot(for source: Subscription) throws -> Snapshot {
        guard let resource else { throw SourceError.invalidList }
        return Snapshot(channels: try Playlist.parse(Data(contentsOf: resource), source: source))
    }
}

extension Subscription {
    var testList: TestList? { TestList.allCases.first { url == $0.url } }
}

enum Loader {
    static func fetch(_ source: Subscription) async throws -> Snapshot {
        if let list = source.testList { return try list.snapshot(for: source) }
        guard Playlist.webURL(source.url.absoluteString) != nil else { throw SourceError.badURL }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 40
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(from: source.url)
            guard let http = response as? HTTPURLResponse else { throw SourceError.offline }
            guard (200...299).contains(http.statusCode) else { throw SourceError.http(http.statusCode) }
            guard http.expectedContentLength <= Playlist.maxSize else { throw SourceError.tooLarge }
            var data = Data()
            for try await byte in bytes {
                if data.count >= Playlist.maxSize { throw SourceError.tooLarge }
                data.append(byte)
            }
            try Task.checkCancellation()
            // Some servers send M3U as HTML. Require a real header in this case.
            if http.mimeType == "text/html" {
                let prefix = String(decoding: data.prefix(512), as: UTF8.self)
                    .drop(while: { $0 == "\u{feff}" || $0.isWhitespace })
                guard prefix.prefix(while: { !$0.isWhitespace }) == "#EXTM3U" else {
                    throw SourceError.invalidList
                }
            }
            let channels = try Playlist.parse(data, source: source, resolvedURL: response.url)
            return Snapshot(channels: channels)
        } catch let error as SourceError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch { throw SourceError.offline }
    }
}
