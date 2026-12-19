import Foundation
public struct FileInspection: Codable {
    public let path: String
    public let byteCount: Int
    public let sha256: String
    public let readable: Bool
    public let writable: Bool
    public let inspectedAt: Date
}
public final class SystemFileInspector {
    private let provider: AuthorizedFileAccessProvider
    public init(provider: AuthorizedFileAccessProvider) { self.provider = provider }
    public func inspect(url: URL, maximumBytes: Int = 8 * 1024 * 1024) throws -> FileInspection {
        guard provider.canRead(url) else { throw SystemAccessError.denied("没有读取授权") }
        let data = try provider.read(url, maximumBytes: maximumBytes)
        return FileInspection(path: url.path, byteCount: data.count,
                              sha256: SafeConfigWriter.sha256(data), readable: true,
                              writable: provider.canWrite(url), inspectedAt: Date())
    }
}
