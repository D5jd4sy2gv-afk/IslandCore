import SwiftUI

/// XML text editor backed by PropertyListSerialization and the verified plist store.
/// Binary plist files are displayed as XML and written back in their original format.
struct IslandPropertyListEditorView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var xml = ""
    @State private var document: IslandPropertyListDocument?
    @State private var backupRecord: ConfigBackupRecord?
    @State private var message = ""
    @State private var showingMessage = false
    @State private var isLoading = true

    private var provider: AppSandboxFileProvider {
        AppSandboxFileProvider(roots: [url.deletingLastPathComponent()])
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView("正在解析 Plist…")
            } else {
                TextEditor(text: $xml)
                    .font(.system(.footnote, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
        }
        .navigationTitle("Plist 编辑")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(isLoading || document == nil)
            }
        }
        .onAppear(perform: load)
        .alert("Plist 操作", isPresented: $showingMessage) {
            if backupRecord != nil {
                Button("恢复上次备份", role: .destructive) { restoreLastBackup() }
            }
            Button("好", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    private func load() {
        defer { isLoading = false }
        do {
            let store = try IslandPropertyListStore(provider: provider)
            let parsed = try store.open(url)
            let xmlData = try PropertyListSerialization.data(
                fromPropertyList: parsed.root,
                format: .xml,
                options: 0
            )
            guard let text = String(data: xmlData, encoding: .utf8) else {
                throw IslandPropertyListError.invalidDocument("无法转换为 UTF-8 XML")
            }
            document = parsed
            xml = text
        } catch {
            message = "解析失败：\(error.localizedDescription)"
            showingMessage = true
        }
    }

    private func save() {
        do {
            guard var current = document else { return }
            guard let data = xml.data(using: .utf8) else {
                throw IslandPropertyListError.invalidDocument("文本编码失败")
            }
            var parsedFormat = PropertyListSerialization.PropertyListFormat.xml
            let root = try PropertyListSerialization.propertyList(
                from: data,
                options: [.mutableContainersAndLeaves],
                format: &parsedFormat
            )
            current.root = root
            let store = try IslandPropertyListStore(provider: provider)
            let result = try store.save(current)
            guard result.verified else { throw SystemAccessError.verificationFailed }
            document = current
            backupRecord = result.backup
            message = "保存成功，SHA-256 回读校验通过。已生成修改前备份。"
            showingMessage = true
        } catch {
            message = "保存失败：\(error.localizedDescription)"
            showingMessage = true
        }
    }

    private func restoreLastBackup() {
        guard let backupRecord else { return }
        do {
            let manager = RestoreManager(provider: provider)
            _ = try manager.restore(backupRecord)
            self.backupRecord = nil
            load()
            message = "已恢复修改前备份，并完成回读校验。"
            showingMessage = true
        } catch {
            message = "恢复失败：\(error.localizedDescription)"
            showingMessage = true
        }
    }
}
