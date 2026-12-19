import Foundation
import CryptoKit

public struct ConfigBackupRecord: Codable, Identifiable {
    public let id: UUID
    public let originalURL: URL
    public let backupFileName: String
    public let sha256: String
    public let byteCount: Int
    public let createdAt: Date
}
public struct VerifiedWriteResult {
    public let backup: ConfigBackupRecord
    public let newSHA256: String
    public let verified: Bool
}
public final class SafeConfigWriter {
    private let provider: AuthorizedFileAccessProvider
    private let backupDirectory: URL
    private var catalogURL: URL { backupDirectory.appendingPathComponent("index.json") }
    public init(provider: AuthorizedFileAccessProvider, backupDirectory: URL? = nil) throws {
        self.provider = provider
        self.backupDirectory = backupDirectory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("IslandCoreBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: self.backupDirectory, withIntermediateDirectories: true)
    }
    public func write(_ newData: Data, to url: URL) throws -> VerifiedWriteResult {
        guard provider.canRead(url), provider.canWrite(url) else {
            throw SystemAccessError.denied("目标文件没有读取和写入授权")
        }
        let original = try provider.read(url, maximumBytes: 32 * 1024 * 1024)
        let backupName = "\(UUID().uuidString).backup"
        let backupURL = backupDirectory.appendingPathComponent(backupName)
        do { try original.write(to: backupURL, options: .atomic) }
        catch { throw SystemAccessError.backupFailed }
        let backup = ConfigBackupRecord(id: UUID(), originalURL: url, backupFileName: backupName,
                                        sha256: Self.sha256(original), byteCount: original.count, createdAt: Date())
        do {
            try appendToCatalog(backup)
        } catch {
            try? FileManager.default.removeItem(at: backupURL)
            throw SystemAccessError.backupFailed
        }
        do {
            try provider.write(url, data: newData)
            let reread = try provider.read(url, maximumBytes: 32 * 1024 * 1024)
            guard Self.sha256(reread) == Self.sha256(newData) else {
                try? provider.write(url, data: original)
                throw SystemAccessError.verificationFailed
            }
            return VerifiedWriteResult(backup: backup, newSHA256: Self.sha256(reread), verified: true)
        } catch {
            try? provider.write(url, data: original)
            throw error
        }
    }

    private func appendToCatalog(_ record: ConfigBackupRecord) throws {
        var records: [ConfigBackupRecord] = []
        if FileManager.default.fileExists(atPath: catalogURL.path) {
            let data = try Data(contentsOf: catalogURL)
            records = try JSONDecoder().decode([ConfigBackupRecord].self, from: data)
        }
        records.append(record)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(records)
        try data.write(to: catalogURL, options: .atomic)
    }

    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
