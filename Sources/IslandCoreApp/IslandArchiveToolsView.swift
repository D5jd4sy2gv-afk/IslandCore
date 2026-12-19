import SwiftUI
import UniformTypeIdentifiers

private enum IslandArchivePickerMode {
    case create
    case extract
}

struct IslandArchiveToolsView: View {
    @State private var pickerMode: IslandArchivePickerMode = .create
    @State private var showingPicker = false
    @State private var status = "压缩包仅在应用文档目录内创建或解压。"
    @State private var showingStatus = false

    private let manager = IslandZipArchive()
    private let files = FileManager.default
    private var documents: URL {
        files.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var body: some View {
        List {
            Section {
                Button {
                    pickerMode = .create
                    showingPicker = true
                } label: {
                    Label("选择文件并创建 ZIP", systemImage: "archivebox")
                }
                Button {
                    pickerMode = .extract
                    showingPicker = true
                } label: {
                    Label("选择 ZIP 并解压", systemImage: "doc.zipper")
                }
            } footer: {
                Text("创建压缩包时可多选文件。解压会自动新建独立文件夹，不覆盖现有文件；路径穿越、符号链接和超大压缩包会被拒绝。")
            }
        }
        .navigationTitle("压缩与解压")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showingPicker,
            allowedContentTypes: [.item],
            allowsMultipleSelection: pickerMode == .create
        ) { result in
            process(result)
        }
        .alert("压缩工具", isPresented: $showingStatus) {
            Button("好", role: .cancel) {}
        } message: {
            Text(status)
        }
    }

    private func process(_ result: Result<[URL], Error>) {
        do {
            let selected = try result.get()
            guard !selected.isEmpty else { return }
            switch pickerMode {
            case .create:
                let localFiles = try selected.map(copyIntoDocuments)
                let output = uniqueURL(baseName: "灵动岛压缩包", extension: "zip")
                try manager.create(from: localFiles, at: output)
                status = "压缩完成：\(output.lastPathComponent)"
            case .extract:
                guard let source = selected.first,
                      source.pathExtension.lowercased() == "zip" else {
                    throw IslandArchiveError.invalidArchive
                }
                let localArchive = try copyIntoDocuments(source)
                let folder = try uniqueFolder(baseName: source.deletingPathExtension().lastPathComponent + " 解压")
                let count = try manager.extract(from: localArchive, to: folder)
                status = "解压完成：\(folder.lastPathComponent)，共处理 \(count) 个条目。"
            }
        } catch {
            status = "操作失败：\(error.localizedDescription)"
        }
        showingStatus = true
    }

    private func copyIntoDocuments(_ source: URL) throws -> URL {
        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        let destination = uniqueURL(baseName: source.deletingPathExtension().lastPathComponent,
                                    extension: source.pathExtension)
        try files.copyItem(at: source, to: destination)
        return destination
    }

    private func uniqueURL(baseName: String, extension ext: String) -> URL {
        var index = 1
        while true {
            let suffix = index == 1 ? "" : " (\(index))"
            let name = baseName + suffix + (ext.isEmpty ? "" : ".\(ext)")
            let candidate = documents.appendingPathComponent(name)
            if !files.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
    }

    private func uniqueFolder(baseName: String) throws -> URL {
        var index = 1
        while true {
            let suffix = index == 1 ? "" : " (\(index))"
            let candidate = documents.appendingPathComponent(baseName + suffix, isDirectory: true)
            if !files.fileExists(atPath: candidate.path) {
                try files.createDirectory(at: candidate, withIntermediateDirectories: true)
                return candidate
            }
            index += 1
        }
    }
}
