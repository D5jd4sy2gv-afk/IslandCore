import Foundation

/// Persists only bookmarks created from URLs explicitly selected by the user.
/// A bookmark is not a privilege escalation: access remains limited to the
/// directory scope granted by the document picker and may be revoked by iOS.
public final class AuthorizedDirectoryBookmarkStore {
    public struct Entry: Codable, Identifiable {
        public let id: UUID
        public let displayName: String
        public let bookmark: Data
        public let createdAt: Date
    }

    private let defaults: UserDefaults
    private let storageKey: String

    public init(defaults: UserDefaults = .standard, storageKey: String = "IslandCore.authorizedDirectoryBookmarks") {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    public func entries() throws -> [Entry] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        return try JSONDecoder().decode([Entry].self, from: data)
    }

    @discardableResult
    public func add(_ selectedDirectory: URL) throws -> Entry {
        let granted = selectedDirectory.startAccessingSecurityScopedResource()
        defer { if granted { selectedDirectory.stopAccessingSecurityScopedResource() } }
        guard granted else {
            throw SystemAccessError.denied("文件 App 未授予所选目录的安全访问范围")
        }
        let values = try selectedDirectory.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory == true else { throw SystemAccessError.invalidPath }
        let bookmark = try selectedDirectory.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let entry = Entry(
            id: UUID(),
            displayName: selectedDirectory.lastPathComponent,
            bookmark: bookmark,
            createdAt: Date()
        )
        var current = try entries()
        current.removeAll { $0.displayName == entry.displayName }
        current.append(entry)
        try persist(current)
        return entry
    }

    public func resolve(_ entry: Entry) throws -> (url: URL, stale: Bool) {
        var stale = false
        let url = try URL(
            resolvingBookmarkData: entry.bookmark,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        guard url.startAccessingSecurityScopedResource() else {
            throw SystemAccessError.denied("保存的目录授权已失效或已被系统撤销，请重新选择目录")
        }
        url.stopAccessingSecurityScopedResource()
        return (url, stale)
    }

    public func remove(_ entry: Entry) throws {
        var current = try entries()
        current.removeAll { $0.id == entry.id }
        try persist(current)
    }

    private func persist(_ entries: [Entry]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        defaults.set(try encoder.encode(entries), forKey: storageKey)
    }
}
