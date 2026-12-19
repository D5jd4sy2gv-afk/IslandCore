import Foundation

/// A bounded property-list document. The original XML/binary format is retained.
public struct IslandPropertyListDocument {
    public let sourceURL: URL
    public let format: PropertyListSerialization.PropertyListFormat
    public var root: Any

    public init(sourceURL: URL, format: PropertyListSerialization.PropertyListFormat, root: Any) {
        self.sourceURL = sourceURL
        self.format = format
        self.root = root
    }
}

public enum IslandPropertyListError: Error, LocalizedError {
    case tooLarge
    case tooManyValues
    case unsupportedFormat
    case invalidDocument(String)

    public var errorDescription: String? {
        switch self {
        case .tooLarge: return "配置文件超过 64 MiB，已停止处理。"
        case .tooManyValues: return "配置项目过多，已停止处理。"
        case .unsupportedFormat: return "此配置格式只支持查看，不支持保存。"
        case .invalidDocument(let reason): return "配置文件无效：\(reason)"
        }
    }
}

public final class IslandPropertyListStore {
    public static let maximumFileBytes = 64 * 1024 * 1024
    public static let maximumValues = 2_000_000

    private let provider: AuthorizedFileAccessProvider
    private let writer: SafeConfigWriter

    public init(provider: AuthorizedFileAccessProvider, backupDirectory: URL? = nil) throws {
        self.provider = provider
        self.writer = try SafeConfigWriter(provider: provider, backupDirectory: backupDirectory)
    }

    public func open(_ url: URL) throws -> IslandPropertyListDocument {
        let data = try provider.read(url, maximumBytes: Self.maximumFileBytes)
        guard data.count <= Self.maximumFileBytes else { throw IslandPropertyListError.tooLarge }

        var format = PropertyListSerialization.PropertyListFormat.xml
        let root: Any
        do {
            root = try PropertyListSerialization.propertyList(
                from: data,
                options: [.mutableContainersAndLeaves],
                format: &format
            )
        } catch {
            throw IslandPropertyListError.invalidDocument(error.localizedDescription)
        }

        var remaining = Self.maximumValues
        guard Self.countValues(root, remaining: &remaining) else {
            throw IslandPropertyListError.tooManyValues
        }
        return IslandPropertyListDocument(sourceURL: url, format: format, root: root)
    }

    /// Saves through SafeConfigWriter: backup first, then write and SHA-256 read-back verification.
    public func save(_ document: IslandPropertyListDocument) throws -> VerifiedWriteResult {
        guard document.format == .xml || document.format == .binary else {
            throw IslandPropertyListError.unsupportedFormat
        }
        var remaining = Self.maximumValues
        guard Self.countValues(document.root, remaining: &remaining) else {
            throw IslandPropertyListError.tooManyValues
        }

        let data: Data
        do {
            data = try PropertyListSerialization.data(
                fromPropertyList: document.root,
                format: document.format,
                options: 0
            )
        } catch {
            throw IslandPropertyListError.invalidDocument(error.localizedDescription)
        }
        guard data.count <= Self.maximumFileBytes else { throw IslandPropertyListError.tooLarge }
        return try writer.write(data, to: document.sourceURL)
    }

    private static func countValues(_ value: Any, remaining: inout Int) -> Bool {
        guard remaining > 0 else { return false }
        remaining -= 1

        if let array = value as? [Any] {
            for child in array where !countValues(child, remaining: &remaining) { return false }
        } else if let dictionary = value as? [String: Any] {
            for child in dictionary.values where !countValues(child, remaining: &remaining) { return false }
        }
        return true
    }
}
