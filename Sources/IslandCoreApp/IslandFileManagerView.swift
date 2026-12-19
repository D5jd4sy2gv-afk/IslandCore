import SwiftUI
import UniformTypeIdentifiers

/// A user-facing workspace limited to files inside the app's Documents directory.
/// External files are copied in only after the user selects them in the system picker.
private struct SelectedIslandFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct IslandFileManagerView: View {
    @State private var files: [URL] = []
    @State private var showingImporter = false
    @State private var showingDirectoryPicker = false
    @State private var authorizedDirectories: [AuthorizedDirectoryBookmarkStore.Entry] = []
    @State private var showingCreateAlert = false
    @State private var newFileName = "新建文本.txt"
    @State private var selectedFile: SelectedIslandFile?
    @State private var notice: String?
    @State private var showingNotice = false

    private let fileManager = FileManager.default
    private var documentsURL: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var body: some View {
        List {
            Section {
                Button {
                    showingImporter = true
                } label: {
                    Label("从文件 App 导入", systemImage: "square.and.arrow.down")
                }
                Button {
                    showingCreateAlert = true
                } label: {
                    Label("新建文本文件", systemImage: "doc.badge.plus")
                }
                Button {
                    showingDirectoryPicker = true
                } label: {
                    Label("授权外部文件夹", systemImage: "folder.badge.plus")
                }
                NavigationLink {
                    IslandArchiveToolsView()
                } label: {
                    Label("压缩与解压", systemImage: "archivebox")
                }
                NavigationLink {
                    IslandTrashManagerView()
                } label: {
                    Label("最近删除", systemImage: "trash")
                }
            } header: {
                Text("文件操作")
            } footer: {
                Text("这里只管理灵动岛 App 自己的文档目录。导入的文件会复制到应用目录，不会自动获得系统目录访问权限。")
            }

            Section("已授权的外部文件夹") {
                if authorizedDirectories.isEmpty {
                    Text("尚未保存外部文件夹授权。")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(authorizedDirectories) { entry in
                        HStack {
                            NavigationLink {
                                AuthorizedDirectoryBrowserView(entry: entry)
                            } label: {
                                Label(entry.displayName, systemImage: "folder.badge.checkmark")
                            }
                            Spacer()
                            Button("移除") { removeDirectory(entry) }
                                .font(.caption)
                        }
                    }
                }
            }

            Section("我的文件（\(files.count)）") {
                if files.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "folder")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary)
                        Text("暂无文件").font(.headline)
                        Text("导入文件或新建文本文件后会显示在这里。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    ForEach(files, id: \.standardizedFileURL) { url in
                        Button {
                            selectedFile = SelectedIslandFile(url: url)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: icon(for: url))
                                    .font(.title2)
                                    .foregroundStyle(.tint)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(url.lastPathComponent)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(fileDescription(url))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .onDelete(perform: deleteFiles)
                }
            }
        }
        .navigationTitle("文件管理")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            refresh()
            loadAuthorizedDirectories()
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            importFiles(result)
        }
        .fileImporter(isPresented: $showingDirectoryPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            do {
                if let directory = try result.get().first {
                    _ = try AuthorizedDirectoryBookmarkStore().add(directory)
                    loadAuthorizedDirectories()
                    present("已保存目录授权。若 iOS 撤销授权或目录移动，可能需要重新选择。")
                }
            } catch {
                present("保存目录授权失败：\(error.localizedDescription)")
            }
        }
        .sheet(item: $selectedFile) { url in
            NavigationStack {
                IslandFileDetailView(url: url.url, onSaved: refresh)
            }
        }
        .alert("新建文本文件", isPresented: $showingCreateAlert) {
            TextField("文件名", text: $newFileName)
            Button("取消", role: .cancel) {}
            Button("创建", action: createFile)
        } message: {
            Text("文件将创建在应用自己的文档目录中。")
        }
        .alert("提示", isPresented: $showingNotice) {
            Button("好", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
    }

    private func loadAuthorizedDirectories() {
        do { authorizedDirectories = try AuthorizedDirectoryBookmarkStore().entries() }
        catch { present("读取目录授权列表失败：\(error.localizedDescription)") }
    }

    private func removeDirectory(_ entry: AuthorizedDirectoryBookmarkStore.Entry) {
        do {
            try AuthorizedDirectoryBookmarkStore().remove(entry)
            loadAuthorizedDirectories()
        } catch { present("移除目录授权失败：\(error.localizedDescription)") }
    }

    private func refresh() {
        do {
            try fileManager.createDirectory(at: documentsURL, withIntermediateDirectories: true)
            files = try fileManager.contentsOfDirectory(at: documentsURL,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles])
                .filter { !["IslandCoreBackups", "IslandCoreTrash"].contains($0.lastPathComponent) }
                .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        } catch {
            present(error.localizedDescription)
        }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            for source in urls {
                let granted = source.startAccessingSecurityScopedResource()
                defer { if granted { source.stopAccessingSecurityScopedResource() } }
                let destination = uniqueDestination(for: source.lastPathComponent)
                try fileManager.copyItem(at: source, to: destination)
            }
            refresh()
        } catch {
            present("导入失败：\(error.localizedDescription)")
        }
    }

    private func uniqueDestination(for name: String) -> URL {
        let candidate = documentsURL.appendingPathComponent(name)
        guard fileManager.fileExists(atPath: candidate.path) else { return candidate }
        let base = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        var index = 2
        while true {
            let suffix = ext.isEmpty ? "" : ".\(ext)"
            let next = documentsURL.appendingPathComponent("\(base) (\(index))\(suffix)")
            if !fileManager.fileExists(atPath: next.path) { return next }
            index += 1
        }
    }

    private func createFile() {
        let trimmed = newFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else {
            present("文件名不能为空，也不能包含路径分隔符。")
            return
        }
        let url = uniqueDestination(for: trimmed)
        do {
            try Data().write(to: url, options: .atomic)
            newFileName = "新建文本.txt"
            refresh()
        } catch {
            present("创建失败：\(error.localizedDescription)")
        }
    }

    private func deleteFiles(at offsets: IndexSet) {
        for index in offsets {
            do { try IslandTrashStore().moveToTrash(files[index]) }
            catch { present("移入最近删除失败：\(error.localizedDescription)") }
        }
        refresh()
    }

    private func icon(for url: URL) -> String {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true ? "folder" :
            (url.pathExtension.lowercased() == "plist" ? "list.bullet.rectangle" :
             (["txt", "md", "json", "xml", "log"].contains(url.pathExtension.lowercased()) ? "doc.text" : "doc"))
    }

    private func fileDescription(_ url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = values?.fileSize ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private func present(_ message: String) {
        notice = message
        showingNotice = true
    }
}

private struct IslandFileDetailView: View {
    let url: URL
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isTextFile = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showError = false
    @State private var savedMessage: String?

    private let maximumEditableBytes = 2 * 1024 * 1024

    var body: some View {
        Group {
            if isLoading {
                ProgressView("正在读取…")
            } else if isTextFile {
                TextEditor(text: $text)
                    .font(.system(.body, design: .monospaced))
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "doc")
                        .font(.system(size: 42))
                        .foregroundStyle(.secondary)
                    Text(url.lastPathComponent).font(.headline)
                    Text("此文件不是受支持的文本格式，或超过 2 MiB 编辑上限。当前可查看文件信息，暂不提供二进制内容编辑。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Text(fileInformation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
        .navigationTitle(url.lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if isTextFile {
                    Button("保存") { save() }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                if url.pathExtension.lowercased() == "plist" {
                    NavigationLink("Plist") {
                        IslandPropertyListEditorView(url: url)
                    }
                } else if ["db", "sqlite", "sqlite3"].contains(url.pathExtension.lowercased()) {
                    NavigationLink("SQLite") {
                        IslandSQLiteBrowserView(url: url)
                    }
                } else {
                    NavigationLink("Hex") {
                        IslandHexViewerView(url: url)
                    }
                }
            }
            ToolbarItem(placement: .bottomBar) {
                ShareLink(item: url) {
                    Label("分享文件", systemImage: "square.and.arrow.up")
                }
            }
        }
        .onAppear(perform: load)
        .alert("文件操作", isPresented: $showError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .overlay(alignment: .bottom) {
            if let savedMessage {
                Text(savedMessage)
                    .font(.caption)
                    .padding(10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 12)
            }
        }
    }

    private var fileInformation: String {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return "大小：\(ByteCountFormatter.string(fromByteCount: Int64(values?.fileSize ?? 0), countStyle: .file))"
    }

    private func load() {
        defer { isLoading = false }
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, size <= maximumEditableBytes else {
                isTextFile = false
                return
            }
            let data = try Data(contentsOf: url)
            guard let value = String(data: data, encoding: .utf8) else {
                isTextFile = false
                return
            }
            text = value
            isTextFile = true
        } catch {
            errorMessage = "读取失败：\(error.localizedDescription)"
            showError = true
        }
    }

    private func save() {
        do {
            let provider = AppSandboxFileProvider(roots: [url.deletingLastPathComponent()])
            let writer = try SafeConfigWriter(provider: provider)
            let result = try writer.write(Data(text.utf8), to: url)
            guard result.verified else { throw SystemAccessError.verificationFailed }
            savedMessage = "已保存并校验 · 备份已生成"
            onSaved()
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
            showError = true
        }
    }
}
