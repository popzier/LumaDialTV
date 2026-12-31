import Foundation
import Security

enum Storage {
    private static let manager = FileManager.default
    #if INTEGRATION
    private static let folder = "org.example.lumadial.tests." + UUID().uuidString
    static func cleanUp() {
        try? manager.removeItem(at: file.deletingLastPathComponent())
        try? manager.removeItem(at: cache(UUID()).deletingLastPathComponent())
    }
    #else
    private static let folder = "org.example.lumadial.player"
    #endif
    private static func cache(_ id: UUID) -> URL {
        manager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(folder).appendingPathComponent(id.uuidString + ".json")
    }

    private static func write(_ data: Data, to url: URL) throws {
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    #if os(tvOS)
    private static let key: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: folder,
        kSecAttrAccount as String: "subscriptions.v1"
    ]
    #else
    private static var file: URL {
        manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(folder).appendingPathComponent("subscriptions.json")
    }
    #endif
    static func load() throws -> Settings? {
        #if os(tvOS)
        var query = key
        query[kSecReturnData as String] = true
        var record: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &record)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = record as? Data else { throw SourceError.storage }
        #else
        guard manager.fileExists(atPath: file.path) else { return nil }
        let data = try Data(contentsOf: file)
        #endif
        return try JSONDecoder().decode(Settings.self, from: data)
    }

    static func save(_ settings: Settings) throws {
        let data = try JSONEncoder().encode(settings)
        #if os(tvOS)
        var attributes: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(key as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            attributes.merge(key) { current, _ in current }
            guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw SourceError.storage }
        } else if status != errSecSuccess { throw SourceError.storage }
        #else
        try write(data, to: file)
        #endif
    }

    static func restore(_ source: Subscription) -> Snapshot? {
        guard let data = try? Data(contentsOf: cache(source.id)) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }
    static func replace(_ id: UUID, with snapshot: Snapshot?) {
        let url = cache(id)
        guard let snapshot else { try? manager.removeItem(at: url); return }
        do { try write(JSONEncoder().encode(snapshot), to: url) }
        catch { try? manager.removeItem(at: url) }
    }
}
