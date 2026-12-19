import SwiftUI

struct IslandBackupManagerView: View {
    @State private var records: [ConfigBackupRecord] = []
    @State private var selectedRecord: ConfigBackupRecord?
    @State private var showingConfirmation = false
    @State private var message = ""
    @State private var showingMessage = false

    private var provider: AppSandboxFileProvider {
        AppSandboxFileProvider(roots: [FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]])
    }

    var body: some View {
        List {
            Section {
                if records.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary)
                        Text("暂无备份记录").font(.headline)
                        Text("使用文件编辑器保存配置后，会自动生成并登记修改前备份。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    ForEach(records) { record in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(record.originalURL.lastPathComponent)
                                .font(.headline)
                                .lineLimit(1)
                            HStack {
                                Text(record.createdAt.formatted(date: .numeric, time: .shortened))
                                Spacer()
                                Text(ByteCountFormatter.string(fromByteCount: Int64(record.byteCount), countStyle: .file))
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            Text("SHA-256  \(record.sha256.prefix(16))…")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Button(role: .destructive) {
                                selectedRecord = record
                                showingConfirmation = true
                            } label: {
                                Label("恢复此备份", systemImage: "arrow.uturn.backward")
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 6)
                    }
                }
            } footer: {
                Text("恢复会覆盖对应目标文件。只有原文件仍位于 App 可访问目录且备份校验通过时，才会执行恢复。")
            }
        }
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .confirmationDialog("确认恢复备份？", isPresented: $showingConfirmation, titleVisibility: .visible) {
            Button("恢复并覆盖当前文件", role: .destructive) {
                restoreSelected()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(selectedRecord.map { "将使用 \($0.backupFileName) 恢复 \($0.originalURL.lastPathComponent)。" } ?? "")
        }
        .alert("备份管理", isPresented: $showingMessage) {
            Button("好", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    private func reload() {
        do {
            records = try RestoreManager(provider: provider).listBackups()
        } catch {
            message = "读取备份列表失败：\(error.localizedDescription)"
            showingMessage = true
        }
    }

    private func restoreSelected() {
        guard let selectedRecord else { return }
        do {
            _ = try RestoreManager(provider: provider).restore(selectedRecord)
            message = "恢复成功，目标文件已完成 SHA-256 回读校验。"
            reload()
        } catch {
            message = "恢复失败：\(error.localizedDescription)"
        }
        showingMessage = true
    }
}
