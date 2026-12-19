import Foundation
import SQLite3

public struct IslandSQLiteCell: Identifiable {
    public let rowID: Int64
    public let column: String
    public let value: String
    public var id: String { "\(rowID):\(column)" }
}

public final class IslandSQLiteSafeStore {
    public init() {}

    public func updateText(_ value: String, table: String, column: String, rowID: Int64, databaseURL: URL) throws -> URL {
        func quoted(_ name: String) -> String { "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let backupFolder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("IslandCoreBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let backupURL = backupFolder.appendingPathComponent("sqlite-\(UUID().uuidString).db")

        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let db else {
            throw SystemAccessError.denied("无法以读写模式打开数据库")
        }
        defer { sqlite3_close(db) }

        var backupDB: OpaquePointer?
        guard sqlite3_open_v2(backupURL.path, &backupDB, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let backupDB else {
            throw SystemAccessError.backupFailed
        }
        defer { sqlite3_close(backupDB) }
        guard let backup = sqlite3_backup_init(backupDB, "main", db, "main") else {
            throw SystemAccessError.backupFailed
        }
        let backupStep = sqlite3_backup_step(backup, -1)
        let backupFinish = sqlite3_backup_finish(backup)
        guard backupStep == SQLITE_DONE, backupFinish == SQLITE_OK else {
            try? FileManager.default.removeItem(at: backupURL)
            throw SystemAccessError.backupFailed
        }

        guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else {
            throw SystemAccessError.denied(String(cString: sqlite3_errmsg(db)))
        }
        let sql = "UPDATE \(quoted(table)) SET \(quoted(column)) = ?1 WHERE rowid = ?2"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw SystemAccessError.denied(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        value.withCString { sqlite3_bind_text(statement, 1, $0, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
        sqlite3_bind_int64(statement, 2, rowID)
        guard sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) == 1 else {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw SystemAccessError.denied(String(cString: sqlite3_errmsg(db)))
        }
        guard sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw SystemAccessError.denied(String(cString: sqlite3_errmsg(db)))
        }
        var check: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check(1)", -1, &check, nil) == SQLITE_OK, let check else {
            throw SystemAccessError.verificationFailed
        }
        defer { sqlite3_finalize(check) }
        guard sqlite3_step(check) == SQLITE_ROW,
              let text = sqlite3_column_text(check, 0),
              String(cString: text) == "ok" else {
            throw SystemAccessError.verificationFailed
        }
        return backupURL
    }
}
