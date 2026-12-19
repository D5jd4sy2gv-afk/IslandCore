import Foundation
import ZIPFoundation

public enum IslandArchiveError: Error, LocalizedError {
    case invalidArchive
    case unsafeEntry(String)
    case expandedSizeLimit
    case entryLimit
    case destinationExists(URL)

    public var errorDescription: String? {
        switch self {
        case .invalidArchive: return "ZIP 文件无法打开或格式无效。"
        case .unsafeEntry(let name): return "压缩包包含不安全的路径：\(name)"
        case .expandedSizeLimit: return "解压后的总大小超过限制。"
        case .entryLimit: return "压缩包内文件数量超过限制。"
        case .destinationExists(let url): return "目标文件已存在：\(url.lastPathComponent)"
        }
    }
}

/// ZIP operations are restricted to URLs the user selected or app-owned URLs.
/// Extraction rejects traversal paths and symbolic links.
public final class IslandZipArchive {
    public static let maximumEntries = 100_000
    public static let defaultMaximumExpandedBytes: UInt64 = 2 * 1024 * 1024 * 1024

    public init() {}

    public func create(from sources: [URL], at archiveURL: URL) throws {
        guard !sources.isEmpty else { throw IslandArchiveError.invalidArchive }
        let archiveGranted = archiveURL.startAccessingSecurityScopedResource()
        defer { if archiveGranted { archiveURL.stopAccessingSecurityScopedResource() } }

        guard !FileManager.default.fileExists(atPath: archiveURL.path) else {
            throw IslandArchiveError.destinationExists(archiveURL)
        }
        guard let archive = Archive(url: archiveURL, accessMode: .create) else {
            throw IslandArchiveError.invalidArchive
        }

        for source in sources {
            let granted = source.startAccessingSecurityScopedResource()
            defer { if granted { source.stopAccessingSecurityScopedResource() } }
            let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { continue }
            let base = source.deletingLastPathComponent()
            try archive.addEntry(with: source.lastPathComponent, relativeTo: base, compressionMethod: .deflate)
        }
    }

    @discardableResult
    public func extract(
        from archiveURL: URL,
        to destinationURL: URL,
        maximumExpandedBytes: UInt64 = defaultMaximumExpandedBytes
    ) throws -> Int {
        let archiveGranted = archiveURL.startAccessingSecurityScopedResource()
        defer { if archiveGranted { archiveURL.stopAccessingSecurityScopedResource() } }
        let destinationGranted = destinationURL.startAccessingSecurityScopedResource()
        defer { if destinationGranted { destinationURL.stopAccessingSecurityScopedResource() } }

        guard let archive = Archive(url: archiveURL, accessMode: .read) else {
            throw IslandArchiveError.invalidArchive
        }
        try FileManager.default.createDirectory(at: destinationURL, withIntermediateDirectories: true)

        guard archive.count <= Self.maximumEntries else { throw IslandArchiveError.entryLimit }
        var totalBytes: UInt64 = 0
        var extracted = 0
        var entryCount = 0
        let root = destinationURL.standardizedFileURL.resolvingSymlinksInPath()

        for entry in archive {
            entryCount += 1
            guard entryCount <= Self.maximumEntries else { throw IslandArchiveError.entryLimit }
            guard let relative = Self.safeRelativePath(entry.path) else {
                throw IslandArchiveError.unsafeEntry(entry.path)
            }
            let (newTotal, overflow) = totalBytes.addingReportingOverflow(UInt64(entry.uncompressedSize))
            guard !overflow, newTotal <= maximumExpandedBytes else {
                throw IslandArchiveError.expandedSizeLimit
            }
            totalBytes = newTotal

            // Do not extract symbolic links or special file types.
            if case .symlink = entry.type { continue }
            guard entry.type == .file || entry.type == .directory else { continue }

            let output = root.appendingPathComponent(relative).standardizedFileURL
            let outputPath = output.path
            let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
            guard outputPath == root.path || outputPath.hasPrefix(rootPrefix) else {
                throw IslandArchiveError.unsafeEntry(entry.path)
            }

            if entry.type == .directory {
                try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            } else {
                try FileManager.default.createDirectory(
                    at: output.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                _ = try archive.extract(entry, to: output)
            }
            extracted += 1
        }
        return extracted
    }

    private static func safeRelativePath(_ raw: String) -> String? {
        let normalized = raw.replacingOccurrences(of: "\\", with: "/")
        guard !normalized.isEmpty,
              !normalized.hasPrefix("/"),
              !normalized.contains("\0"),
              !normalized.contains(":") else { return nil }
        let components = normalized.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return components.joined(separator: "/")
    }
}
