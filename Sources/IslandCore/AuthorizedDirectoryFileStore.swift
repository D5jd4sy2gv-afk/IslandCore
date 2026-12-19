import Foundation

public struct AuthorizedDirectoryItem: Identifiable {
    public let relativePath: String
    public let name: String
    public let isDirectory: Bool
    public let byteCount: Int64
    public var id: String { relativePath }
}

public struct AuthorizedExternalWriteResult {
    public let backupURL: URL
    public let sha256: String
    public let verified: Bool
}

/// Performs each operation while the selected directory's security scope is active.
/// Only descendants of the user-selected directory are accepted.
public final class AuthorizedDirectoryFileStore {
    private let bookmarks: AuthorizedDirectoryBookmarkStore
    private let fileManager: FileManager
    private let maximumReadBytes: Int

    public init(
        bookmarks: AuthorizedDirectoryBookmarkStore = AuthorizedDirectoryBookmarkStore(),
        fileManager: FileManager = .default,
        maximumReadBytes: Int = 16 * 1024 * 1024
    ) {
        self.bookmarks = bookmarks
        self.fileManager = fileManager
        self.maximumReadBytes = maximumReadBytes
    }

    public func list(_ entry: AuthorizedDirectoryBookmarkStore.Entry, relativePath: String = "") throws -> [AuthorizedDirectoryItem] {
        let root = try withAuthorizedRoot(entry) { root in
            let directory = try resolve(relativePath, under: root, allowRoot: true)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                throw SystemAccessError.invalidPath
            }
            let urls = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )
            return try urls.compactMap { url -> AuthorizedDirectoryItem? in
                let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
                guard isDescendant(resolved, of: root) else { return nil }
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                let name = url.lastPathComponent
                let childPath = relativePath.isEmpty ? name : relativePath + "/" + name
                return AuthorizedDirectoryItem(
                    relativePath: childPath,
                    name: name,
                    isDirectory: values.isDirectory == true,
                    byteCount: Int64(values.fileSize ?? 0)
                )
            }.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        }
        return root
    }

    public func read(_ entry: AuthorizedDirectoryBookmarkStore.Entry, relativePath: String) throws -> Data {
        try withAuthorizedRoot(entry) { root in
            let target = try resolve(relativePath, under: root, allowRoot: false)
            let values = try target.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            guard values.isDirectory != true else { throw SystemAccessError.invalidPath }
            if let size = values.fileSize, size > maximumReadBytes {
                throw SystemAccessError.denied("文件超过 16 MiB 读取上限")
            }
            return try Data(contentsOf: target)
        }
    }

    /// Writes only an existing file. A copy is stored in the app's private backup
    /// directory before replacement; the result is returned only after SHA-256 read-back.
    public func write(
        _ data: Data,
        to entry: AuthorizedDirectoryBookmarkStore.Entry,
        relativePath: String
    ) throws -> AuthorizedExternalWriteResult {
        guard data.count <= maximumReadBytes else {
            throw SystemAccessError.denied("新文件内容超过 16 MiB 写入上限")
        }
        return try withAuthorizedRoot(entry) { root in
            let target = try resolve(relativePath, under: root, allowRoot: false)
            let values = try target.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            guard values.isDirectory != true else { throw SystemAccessError.invalidPath }
            guard fileManager.isReadableFile(atPath: target.path),
                  fileManager.isWritableFile(atPath: target.path) else {
                throw SystemAccessError.denied("当前授权目录中的目标文件不可读或不可写")
            }
            if let size = values.fileSize, size > maximumReadBytes {
                throw SystemAccessError.denied("原文件超过 16 MiB 备份上限")
            }
            let original = try Data(contentsOf: target)
            let backupDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("IslandCoreBackups/ExternalDirectoryWrites", isDirectory: true)
            try fileManager.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            let backupURL = backupDirectory.appendingPathComponent("\(UUID().uuidString)-\(target.lastPathComponent)")
            do {
                try original.write(to: backupURL, options: .atomic)
            } catch {
                throw SystemAccessError.backupFailed
            }

            do {
                try data.write(to: target, options: .atomic)
                let reread = try Data(contentsOf: target)
                let digest = SafeConfigWriter.sha256(reread)
                guard digest == SafeConfigWriter.sha256(data) else {
                    throw SystemAccessError.verificationFailed
                }
                return AuthorizedExternalWriteResult(backupURL: backupURL, sha256: digest, verified: true)
            } catch {
                do {
                    try original.write(to: target, options: .atomic)
                    let restored = try Data(contentsOf: target)
                    guard SafeConfigWriter.sha256(restored) == SafeConfigWriter.sha256(original) else {
                        throw SystemAccessError.verificationFailed
                    }
                } catch {
                    throw SystemAccessError.verificationFailed
                }
                throw error
            }
        }
    }

    private func withAuthorizedRoot<T>(
        _ entry: AuthorizedDirectoryBookmarkStore.Entry,
        operation: (URL) throws -> T
    ) throws -> T {
        let resolved = try bookmarks.resolve(entry)
        let root = resolved.url.standardizedFileURL.resolvingSymlinksInPath()
        guard root.startAccessingSecurityScopedResource() else {
            throw SystemAccessError.denied("目录授权已失效，请重新选择文件夹")
        }
        defer { root.stopAccessingSecurityScopedResource() }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw SystemAccessError.invalidPath
        }
        return try operation(root)
    }

    private func resolve(_ relativePath: String, under root: URL, allowRoot: Bool) throws -> URL {
        if relativePath.isEmpty {
            guard allowRoot else { throw SystemAccessError.invalidPath }
            return root
        }
        let components = relativePath.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !components.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains(":") && !$0.contains("\0") }),
              !relativePath.hasPrefix("/") else {
            throw SystemAccessError.invalidPath
        }
        let candidate = components.reduce(root) { $0.appendingPathComponent($1) }
            .standardizedFileURL.resolvingSymlinksInPath()
        guard isDescendant(candidate, of: root) else { throw SystemAccessError.invalidPath }
        return candidate
    }

    private func isDescendant(_ candidate: URL, of root: URL) -> Bool {
        let base = root.standardizedFileURL.resolvingSymlinksInPath().path
        let path = candidate.standardizedFileURL.resolvingSymlinksInPath().path
        return path == base || path.hasPrefix(base.hasSuffix("/") ? base : base + "/")
    }
}
