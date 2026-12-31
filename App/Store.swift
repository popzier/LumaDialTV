import Combine
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published private(set) var library = Library()
    @Published private(set) var busy = Set<UUID>()
    @Published private(set) var errors: [UUID: String] = [:]
    @Published var alert: String?
    private var locked = false
    private let disk = DispatchQueue(label: "LumaDial.cache", qos: .utility)
    #if os(macOS)
    let share = PlaylistShare()
    private var observer: AnyCancellable?
    #endif

    init() {
        #if os(macOS)
        observer = share.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        #endif
        do {
            let saved = try Storage.load()
            library.settings = saved ?? Settings(sources: TestList.available.map { $0.source() })
            if saved == nil && !library.settings.sources.isEmpty { try Storage.save(library.settings) }
            for source in library.settings.sources {
                if let list = source.testList {
                    do { library.snapshots[source.id] = try list.snapshot(for: source) }
                    catch { errors[source.id] = error.localizedDescription }
                } else {
                    library.snapshots[source.id] = Storage.restore(source)
                }
            }
        } catch {
            locked = true
            alert = "无法读取订阅配置。为保护已有数据，本次打开不会覆盖配置。"
        }
    }

    var missingTestLists: [TestList] {
        TestList.available.filter { list in !library.settings.sources.contains { $0.url == list.url } }
    }

    func restoreTestLists() {
        var next = library
        do {
            for list in missingTestLists {
                let source = list.source()
                try next.save(source, result: list.snapshot(for: source))
            }
            try commit(next)
        } catch { alert = error.localizedDescription }
    }

    private func commit(_ next: Library) throws {
        guard !locked else { throw SourceError.storage }
        if next.settings != library.settings {
            do { try Storage.save(next.settings) }
            catch { throw SourceError.storage }
        }
        library = next
        #if os(macOS)
        share.update(next)
        #endif
    }

    func save(_ source: Subscription) async throws {
        try library.settings.validate(source)
        guard busy.insert(source.id).inserted else { throw SourceError.offline }
        defer { busy.remove(source.id) }
        let snapshot = try await Loader.fetch(source)
        try Task.checkCancellation()
        var next = library
        try next.save(source, result: snapshot)
        try commit(next)
        errors[source.id] = nil
        if source.testList == nil { disk.async { Storage.replace(source.id, with: snapshot) } }
    }

    func refresh(_ id: UUID) async {
        guard !busy.contains(id), let source = library.active.first(where: { $0.id == id }) else { return }
        do { try await save(source) }
        catch { if !Task.isCancelled { errors[id] = error.localizedDescription } }
    }

    func refreshAll(staleOnly: Bool = false) async {
        let ids = library.active.filter { $0.testList == nil }.filter {
            !staleOnly || (library.snapshots[$0.id]?.updated.timeIntervalSinceNow ?? -.infinity) < -3600
        }.map(\.id)
        await withTaskGroup(of: Void.self) { group in
            for (index, id) in ids.enumerated() {
                if index >= 4 { await group.next() }
                if Task.isCancelled { break }
                group.addTask { await self.refresh(id) }
            }
        }
    }

    func toggle(_ id: UUID) {
        var next = library
        guard !busy.contains(id), let index = next.settings.sources.firstIndex(where: { $0.id == id }) else { return }
        next.settings.sources[index].enabled.toggle()
        do {
            try commit(next)
            if next.settings.sources[index].enabled && next.settings.sources[index].testList == nil { Task { await refresh(id) } }
        } catch { alert = error.localizedDescription }
    }

    func remove(_ source: Subscription) {
        guard !busy.contains(source.id) else { return }
        var next = library
        next.remove(source)
        do {
            try commit(next)
            errors[source.id] = nil
            disk.async { Storage.replace(source.id, with: nil) }
        } catch { alert = error.localizedDescription }
    }

    func star(_ channel: Channel) {
        var next = library
        if !next.settings.favorites.insert(channel.id).inserted {
            next.settings.favorites.remove(channel.id)
        }
        do { try commit(next) } catch { alert = error.localizedDescription }
    }
}
