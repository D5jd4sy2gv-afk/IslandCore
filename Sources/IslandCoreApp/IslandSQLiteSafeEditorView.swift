import SwiftUI
import SQLite3

private struct EditableSQLiteRow: Identifiable {
    let id: Int64
    let cells: [String]
}

struct IslandSQLiteSafeEditorView: View {
    let url: URL
    @State private var tables: [String] = []
    @State private var table = ""
    @State private var columns: [String] = []
    @State private var rows: [EditableSQLiteRow] = []
    @State private var selected: (rowID: Int64, column: String)?
    @State private var newValue = ""
    @State private var message = ""
    @State private var showingMessage = false

    var body: some View {
        List {
            Section {
                Text("每次修改前都会创建 SQLite 在线备份，并使用事务写入及 quick_check 完整性检查。仅支持普通 rowid 数据表；BLOB、视图和无 rowid 表不支持。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("数据表") {
                Picker("选择数据表", selection: $table) {
                    ForEach(tables, id: \.self) { Text($0).tag($0) }
                }
                .onChange(of: table) { _ in loadRows() }
            }
            Section("记录（最多显示 100 条）") {
                ForEach(rows) { row in
                    Section("rowid: \(row.id)") {
                        ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                            Button {
                                selected = (row.id, column)
                                newValue = row.cells[index]
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(column).font(.caption).foregroundStyle(.secondary)
                                    Text(row.cells[index]).font(.system(.footnote, design: .monospaced)).foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("SQLite 安全编辑")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadTables)
        .sheet(isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
            NavigationStack {
                Form {
                    TextField("新值（按文本保存）", text: $newValue, axis: .vertical)
                        .lineLimit(3...8)
                }
                .navigationTitle("编辑单元格")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { selected = nil } }
                    ToolbarItem(placement: .confirmationAction) { Button("保存", action: save) }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .alert("SQLite", isPresented: $showingMessage) {
            Button("好", role: .cancel) {}
        } message: { Text(message) }
    }

    private func openReadOnly() -> OpaquePointer? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            if let db { sqlite3_close(db) }
            return nil
        }
        return db
    }

    private func loadTables() {
        guard let db = openReadOnly() else { show("无法打开数据库。"); return }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name", -1, &statement, nil) == SQLITE_OK else {
            show("无法读取数据表。"); return
        }
        defer { sqlite3_finalize(statement) }
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = sqlite3_column_text(statement, 0) { tables.append(String(cString: value)) }
        }
        table = tables.first ?? ""
        loadRows()
    }

    private func loadRows() {
        guard !table.isEmpty, let db = openReadOnly() else { rows = []; columns = []; return }
        defer { sqlite3_close(db) }
        let quoted = "\"" + table.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT rowid, * FROM \(quoted) LIMIT 100", -1, &statement, nil) == SQLITE_OK,
              let statement else {
            show("该表可能是视图或 WITHOUT ROWID 表，不支持当前编辑方式。")
            rows = []; columns = []; return
        }
        defer { sqlite3_finalize(statement) }
        let count = Int(sqlite3_column_count(statement)) - 1
        columns = (0..<count).map { String(cString: sqlite3_column_name(statement, Int32($0 + 1))) }
        var result: [EditableSQLiteRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let rowID = sqlite3_column_int64(statement, 0)
            var values: [String] = []
            for index in 0..<count {
                let column = Int32(index + 1)
                switch sqlite3_column_type(statement, column) {
                case SQLITE_INTEGER: values.append(String(sqlite3_column_int64(statement, column)))
                case SQLITE_FLOAT: values.append(String(sqlite3_column_double(statement, column)))
                case SQLITE_TEXT:
                    if let value = sqlite3_column_text(statement, column) { values.append(String(cString: value)) }
                    else { values.append("") }
                case SQLITE_BLOB: values.append("（BLOB，不可编辑）")
                default: values.append("NULL")
                }
            }
            result.append(EditableSQLiteRow(id: rowID, cells: values))
        }
        rows = result
    }

    private func save() {
        guard let selected else { return }
        do {
            let backup = try IslandSQLiteSafeStore().updateText(
                newValue, table: table, column: selected.column,
                rowID: selected.rowID, databaseURL: url
            )
            self.selected = nil
            loadRows()
            show("保存成功，完整性检查通过。备份文件：\(backup.lastPathComponent)")
        } catch { show("保存失败：\(error.localizedDescription)") }
    }

    private func show(_ value: String) {
        message = value
        showingMessage = true
    }
}
