import Foundation
/// Reads/writes files selected by the user through UIDocumentPicker or a
/// security-scoped bookmark. Access is limited to the scope granted by iOS.
public final class AuthorizedDocumentStore {
    public init() {}
    public func read(from url: URL, maximumBytes: Int = 16 * 1024 * 1024) throws -> Data {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values.fileSize, size > maximumBytes {
            throw SystemAccessError.denied("文件超过读取大小限制")
        }
        return try Data(contentsOf: url)
    }
    public func write(_ data: Data, to url: URL) throws {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        guard granted else { throw SystemAccessError.denied("系统没有授予此文件的安全访问范围") }
        try data.write(to: url, options: .atomic)
        let reread = try Data(contentsOf: url)
        guard SafeConfigWriter.sha256(reread) == SafeConfigWriter.sha256(data) else {
            throw SystemAccessError.verificationFailed
        }
    }
}
