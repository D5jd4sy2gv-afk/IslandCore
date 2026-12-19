import SwiftUI
import SQLite3

private struct IslandSQLiteTable: Identifiable {
    let name: String
    let kind: String
    var id: String { name }
}

private struct IslandSQLiteTableData {
    let columns: [String]
    let rows: [[String]]
}

private enum IslandSQLiteError: Error, LocalizedError {
    case open(String)
    case query(String)
    case invalidTableName

    var errorDescription: String? {
        switch self {
        case .open(let reason): return "无法打开 SQLite 数据库：\(reason)"
        case .query(let reason): return "读取数据库失败：\(reason)"
        case .invalidTableName: return "表名称无效。"
        }
    }
}

/// Read-only SQLite inspection. No SQL editing or write connection is exposed.
private enum IslandSQLiteReader {
    static func tables(in url: URL) throws -> [IslandSQLiteTable] {
        let db = try open(url)
        defer { sqlite3_close(db) }
        let sql = "SELECT name, type FROM sqlite_master WHERE type IN ('table','view') AND name NOT LIKE 'sqlite_%' ORDER BY name"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw IslandSQLiteError.query(errorText(db))
        }
        defer { sqlite3_finalize(statement) }
        var result: [IslandSQLiteTable] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let name = columnString(statement, 0)
            let kind = columnString(statement, 1)
            result.append(IslandSQLiteTable(name: name, kind: kind))
            if result.count >= 1000 { break }
        }
        return result
    }

    static func read(_ table: String, in url: URL) throws -> IslandSQLiteTableData {
        guard !table.isEmpty, !table.contains("\0") else { throw IslandSQLiteError.invalidTableName }
        let db = try open(url)
        defer { sqlite3_close(db) }
        let escaped = table.replacingOccurrences(of: "\"", with: "\"\"")
        let sql = "SELECT * FROM \"\(escaped)\" LIMIT 100"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw IslandSQLiteError.query(errorText(db))
        }
        defer { sqlite3_finalize(statement) }
        let count = Int(sqlite3_column_count(statement))
        let columns = (0..<count).map { index in
            String(cString: sqlite3_column_name(statement, Int32(index)))
        }
        var rows: [[String]] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            var row: [String] = []
            for index in 0..<count {
                row.append(value(statement, Int32(index)))
            }
            rows.append(row)
        }
        return IslandSQLiteTableData(columns: columns, rows: rows)
    }

    private static func open(_ url: URL) throws -> OpaquePointer {
        var db: OpaquePointer?
        let result = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        guard result == SQLITE_OK, let db else {
            let reason = db.map(errorText) ?? "SQLite 返回错误码 \(result)"
            if let db { sqlite3_close(db) }
            throw IslandSQLiteError.open(reason)
        }
        return db
    }

    private static func errorText(_ db: OpaquePointer) -> String {
        String(cString: sqlite3_errmsg(db))
    }

    private static func columnString(_ statement: OpaquePointer?, _ index: Int32) -> String {
        guard let pointer = sqlite3_column_text(statement, index) else { return "" }
        let length = Int(sqlite3_column_bytes(statement, index))
        return String(decoding: UnsafeBufferPointer(start: pointer, count: length), as: UTF8.self)
    }

    private static func value(_ statement: OpaquePointer?, _ index: Int32) -> String {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_INTEGER:
            return String(sqlite3_column_int64(statement, index))
        case SQLITE_FLOAT:
            return String(sqlite3_column_double(statement, index))
        case SQLITE_TEXT:
            return columnString(statement, index)
        case SQLITE_BLOB:
            let count = Int(sqlite3_column_bytes(statement, index))
            guard count > 0, let bytes = sqlite3_column_blob(statement, index) else { return "（空 BLOB）" }
            let data = Data(bytes: bytes, count: count)
            return "BLOB · " + data.map { String(format: "%02X", $0) }.joined()
        default:
            return "NULL"
        }
    }
}

struct IslandSQLiteBrowserView: View {
    let url: URL
    @State private var tables: [IslandSQLiteTable] = []
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var isLoading = true

    var body: some View {
        List {
            Section {
                HStack {
                    Text("数据库")
                    Spacer()
                    Text(url.lastPathComponent)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack {
                    Text("表与视图")
                    Spacer()
                    Text("\(tables.count)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Section("数据表") {
                if isLoading {
                    ProgressView("正在读取…")
                } else if tables.isEmpty {
                    Text("没有找到用户数据表或视图。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(tables) { table in
                        NavigationLink {
                            IslandSQLiteTableView(url: url, table: table)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(table.name)
                                    .foregroundStyle(.primary)
                                Text(table.kind == "view" ? "视图" : "数据表")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("SQLite 查看器")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink("安全编辑") {
                    IslandSQLiteSafeEditorView(url: url)
                }
            }
        }
        .onAppear(perform: load)
        .alert("SQLite", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() {
        defer { isLoading = false }
        do {
            tables = try IslandSQLiteReader.tables(in: url)
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
}

private struct IslandSQLiteTableView: View {
    let url: URL
    let table: IslandSQLiteTable
    @State private var data: IslandSQLiteTableData?
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var isLoading = true

    var body: some View {
        List {
            if isLoading {
                ProgressView("正在读取数据…")
            } else if let data {
                Section {
                    Text("显示前 \(data.rows.count) 条记录（最多 100 条）。此查看器以只读方式打开数据库。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(data.rows.enumerated()), id: \.offset) { rowIndex, row in
                    Section("记录 \(rowIndex + 1)") {
                        ForEach(Array(data.columns.enumerated()), id: \.offset) { columnIndex, column in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(column)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(row.indices.contains(columnIndex) ? row[columnIndex] : "")
                                    .font(.system(.footnote, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(table.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .alert("SQLite", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() {
        defer { isLoading = false }
        do {
            data = try IslandSQLiteReader.read(table.name, in: url)
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
}
