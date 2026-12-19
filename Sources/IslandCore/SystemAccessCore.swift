import Foundation

public enum SystemAccessError: Error, LocalizedError {
    case unavailable
    case denied(String)
    case invalidPath
    case changedSinceInspection
    case verificationFailed
    case backupFailed

    public var errorDescription: String? {
        switch self {
        case .unavailable: return "没有可用的文件访问授权。"
        case .denied(let reason): return "访问被拒绝：\(reason)"
        case .invalidPath: return "文件位置无效。"
        case .changedSinceInspection: return "目标文件已变化，已停止写入。"
        case .verificationFailed: return "写入后的回读校验失败。"
        case .backupFailed: return "备份失败，已停止写入。"
        }
    }
}

/// Implementations must use app-owned URLs or URLs explicitly granted by the user.
public protocol AuthorizedFileAccessProvider {
    func canRead(_ url: URL) -> Bool
    func canWrite(_ url: URL) -> Bool
    func read(_ url: URL, maximumBytes: Int) throws -> Data
    func write(_ url: URL, data: Data) throws
}

/// Safe default provider: only accesses URLs inside this app's sandbox.
public final class AppSandboxFileProvider: AuthorizedFileAccessProvider {
    private let roots: [URL]
    public init(roots: [URL] = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)) {
        self.roots = roots.map { $0.standardizedFileURL.resolvingSymlinksInPath() }
    }
    private func isInsideRoot(_ url: URL) -> Bool {
        let candidate = url.standardizedFileURL.resolvingSymlinksInPath().path
        return roots.contains { root in
            let base = root.path.hasSuffix("/") ? root.path : root.path + "/"
            return candidate == root.path || candidate.hasPrefix(base)
        }
    }
    public func canRead(_ url: URL) -> Bool {
        isInsideRoot(url) && FileManager.default.isReadableFile(atPath: url.path)
    }
    public func canWrite(_ url: URL) -> Bool {
        isInsideRoot(url) && FileManager.default.isWritableFile(atPath: url.path)
    }
    public func read(_ url: URL, maximumBytes: Int) throws -> Data {
        guard canRead(url) else { throw SystemAccessError.denied("文件不在 App 可访问目录内") }
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values.fileSize, size > maximumBytes { throw SystemAccessError.denied("文件超过读取大小限制") }
        return try Data(contentsOf: url, options: [.mappedIfSafe])
    }
    public func write(_ url: URL, data: Data) throws {
        guard canWrite(url) else { throw SystemAccessError.denied("文件不在 App 可写目录内") }
        try data.write(to: url, options: .atomic)
    }
}
