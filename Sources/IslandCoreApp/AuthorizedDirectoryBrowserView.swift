import SwiftUI

struct AuthorizedDirectoryBrowserView: View {
    let entry: AuthorizedDirectoryBookmarkStore.Entry
    var relativePath: String = ""

    @State private var items: [AuthorizedDirectoryItem] = []
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var isLoading = true

    private let store = AuthorizedDirectoryFileStore()

    var body: some View {
        Group {
            if isLoading {
                ProgressView("正在读取授权目录…")
            } else if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder").font(.system(size: 32)).foregroundStyle(.secondary)
                    Text("此文件夹为空").font(.headline)
                    Text("当前授权范围内没有可显示的文件。").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text("\(items.count) 个项目").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            load()
                        } label: {
                            Label("重新读取", systemImage: "arrow.clockwise")
                        }
                        .font(.caption)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    List {
                    ForEach(items) { item in
                        if item.isDirectory {
                            NavigationLink {
                                AuthorizedDirectoryBrowserView(entry: entry, relativePath: item.relativePath)
                            } label: {
                                itemRow(item)
                            }
                        } else {
                            NavigationLink {
                                AuthorizedExternalFileDetailView(entry: entry, relativePath: item.relativePath)
                            } label: {
                                itemRow(item)
                            }
                        }
                    }
                    }
                }
            }
        }
        .navigationTitle(relativePath.isEmpty ? entry.displayName : URL(fileURLWithPath: relativePath).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .alert("目录访问失败", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func itemRow(_ item: AuthorizedDirectoryItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                .foregroundColor(item.isDirectory ? .blue : .secondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).foregroundStyle(.primary).lineLimit(1)
                if !item.isDirectory {
                    Text(ByteCountFormatter.string(fromByteCount: item.byteCount, countStyle: .file))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        do {
            items = try store.list(entry, relativePath: relativePath)
        } catch {
            items = []
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
}

private struct AuthorizedExternalFileDetailView: View {
    let entry: AuthorizedDirectoryBookmarkStore.Entry
    let relativePath: String

    @State private var text = ""
    @State private var isEditableText = false
    @State private var fileSize: Int64 = 0
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var savedMessage: String?

    private let store = AuthorizedDirectoryFileStore()
    private let maximumEditableBytes = 2 * 1024 * 1024

    var body: some View {
        Group {
            if isLoading {
                ProgressView("正在读取文件…")
            } else if isEditableText {
                TextEditor(text: $text)
                    .font(.system(.body, design: .monospaced))
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "doc").font(.system(size: 38)).foregroundStyle(.secondary)
                    Text("仅支持读取").font(.headline)
                    Text("文件大小：\(ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file))。当前文件不是 UTF-8 文本，或超过 2 MiB 编辑上限。")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding()
            }
            if isEditableText {
                Button {
                    save()
                } label: {
                    Label("保存并验证", systemImage: "checkmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding()
            }
        }
        .navigationTitle(URL(fileURLWithPath: relativePath).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if let savedMessage {
                Text(savedMessage)
                    .font(.caption)
                    .padding(10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 12)
            }
        }
        .onAppear(perform: load)
        .alert("文件操作失败", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        do {
            let data = try store.read(entry, relativePath: relativePath)
            fileSize = Int64(data.count)
            guard data.count <= maximumEditableBytes,
                  let decoded = String(data: data, encoding: .utf8) else {
                isEditableText = false
                return
            }
            text = decoded
            isEditableText = true
        } catch {
            errorMessage = "读取失败：\(error.localizedDescription)"
            showingError = true
        }
    }

    private func save() {
        do {
            let result = try store.write(Data(text.utf8), to: entry, relativePath: relativePath)
            guard result.verified else { throw SystemAccessError.verificationFailed }
            savedMessage = "保存成功 · 已备份并回读校验"
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
            showingError = true
        }
    }
}
