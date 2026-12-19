import Foundation
public final class RestoreManager {
    private let provider: AuthorizedFileAccessProvider
    private let backupDirectory: URL
    public init(provider: AuthorizedFileAccessProvider, backupDirectory: URL? = nil) {
        self.provider = provider
        self.backupDirectory = backupDirectory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("IslandCoreBackups", isDirectory: true)
    }
    public func listBackups() throws -> [ConfigBackupRecord] {
        let catalogURL = backupDirectory.appendingPathComponent("index.json")
        guard FileManager.default.fileExists(atPath: catalogURL.path) else { return [] }
        let data = try Data(contentsOf: catalogURL)
        return try JSONDecoder().decode([ConfigBackupRecord].self, from: data)
            .sorted { $0.createdAt > $1.createdAt }
    }

    @discardableResult public func restore(_ record: ConfigBackupRecord) throws -> Bool {
        guard provider.canRead(record.originalURL), provider.canWrite(record.originalURL) else {
            throw SystemAccessError.denied("没有恢复目标的访问授权")
        }
        let backupURL = backupDirectory.appendingPathComponent(record.backupFileName)
        let data = try Data(contentsOf: backupURL)
        guard SafeConfigWriter.sha256(data) == record.sha256 else { throw SystemAccessError.backupFailed }
        try provider.write(record.originalURL, data: data)
        let restored = try provider.read(record.originalURL, maximumBytes: 32 * 1024 * 1024)
        guard SafeConfigWriter.sha256(restored) == record.sha256 else { throw SystemAccessError.verificationFailed }
        return true
    }
}
