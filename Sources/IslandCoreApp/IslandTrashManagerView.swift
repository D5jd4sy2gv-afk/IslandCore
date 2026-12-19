import SwiftUI

struct IslandTrashManagerView: View {
    @State private var records: [IslandTrashRecord] = []
    @State private var selectedRecord: IslandTrashRecord?
    @State private var showingDeleteConfirmation = false
    @State private var message = ""
    @State private var showingMessage = false

    var body: some View {
        List {
            Section {
                if records.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "trash")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary)
                        Text("回收站为空").font(.headline)
                        Text("在文件管理器中删除的项目会先移动到这里。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    ForEach(records) { record in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(record.originalName)
                                .font(.headline)
                                .lineLimit(1)
                            Text(record.trashedAt.formatted(date: .numeric, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack {
                                Button {
                                    restore(record)
                                } label: {
                                    Label("恢复", systemImage: "arrow.uturn.backward")
                                }
                                .buttonStyle(.bordered)
                                Button(role: .destructive) {
                                    selectedRecord = record
                                    showingDeleteConfirmation = true
                                } label: {
                                    Label("永久删除", systemImage: "trash")
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            } footer: {
                Text("恢复时如原文件名已存在，会自动添加编号。永久删除后无法通过灵动岛恢复。")
            }
        }
        .navigationTitle("最近删除")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .confirmationDialog("永久删除此项目？", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
            Button("永久删除", role: .destructive) {
                deleteSelected()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(selectedRecord?.originalName ?? "")
        }
        .alert("最近删除", isPresented: $showingMessage) {
            Button("好", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    private func reload() {
        do {
            records = try IslandTrashStore().list()
        } catch {
            message = "读取回收站失败：\(error.localizedDescription)"
            showingMessage = true
        }
    }

    private func restore(_ record: IslandTrashRecord) {
        do {
            try IslandTrashStore().restore(record)
            message = "已恢复：\(record.originalName)"
            reload()
        } catch {
            message = "恢复失败：\(error.localizedDescription)"
        }
        showingMessage = true
    }

    private func deleteSelected() {
        guard let selectedRecord else { return }
        do {
            try IslandTrashStore().deletePermanently(selectedRecord)
            message = "已永久删除：\(selectedRecord.originalName)"
            reload()
        } catch {
            message = "永久删除失败：\(error.localizedDescription)"
        }
        showingMessage = true
    }
}
