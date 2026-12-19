import SwiftUI

private struct IslandHexLine: Identifiable {
    let index: Int
    let hex: String
    let ascii: String
    var id: Int { index }
}

struct IslandHexViewerView: View {
    let url: URL
    @State private var data = Data()
    @State private var fileSize: UInt64 = 0
    @State private var offset: UInt64 = 0
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var isLoading = true

    private let pageSize = 4096
    private var lines: [IslandHexLine] {
        stride(from: 0, to: data.count, by: 16).map { start in
            let end = min(start + 16, data.count)
            let slice = data[start..<end]
            let hex = slice.map { String(format: "%02X", $0) }.joined(separator: " ")
            let ascii = String(bytes: slice.map { (32...126).contains($0) ? $0 : 46 }, encoding: .ascii) ?? ""
            return IslandHexLine(index: start, hex: hex, ascii: ascii)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(url.lastPathComponent).font(.headline).lineLimit(1)
                    Text("文件大小：\(ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(format: "0x%08llX", offset))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding()

            Divider()

            HStack {
                NavigationLink {
                    IslandHexEditorView(url: url)
                } label: {
                    Label("编辑字节", systemImage: "pencil")
                }
                .buttonStyle(.bordered)
                Spacer()
                Text("只支持已授权且不超过 16 MiB 的文件")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            if isLoading {
                Spacer()
                ProgressView("正在读取…")
                Spacer()
            } else {
                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        ForEach(lines) { line in
                            HStack(alignment: .top, spacing: 12) {
                                Text(String(format: "%08llX", offset + UInt64(line.index)))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 82, alignment: .trailing)
                                Text(line.hex)
                                    .foregroundStyle(.primary)
                                    .frame(width: 390, alignment: .leading)
                                Text(line.ascii)
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 100, alignment: .leading)
                            }
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                        }
                    }
                    .padding(12)
                }
            }

            Divider()
            HStack {
                Button {
                    offset = offset >= UInt64(pageSize) ? offset - UInt64(pageSize) : 0
                    loadPage()
                } label: {
                    Label("上一页", systemImage: "chevron.left")
                }
                .disabled(offset == 0 || isLoading)
                Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: Int64(min(offset + UInt64(data.count), fileSize)), countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    guard offset + UInt64(data.count) < fileSize else { return }
                    offset += UInt64(data.count)
                    loadPage()
                } label: {
                    Label("下一页", systemImage: "chevron.right")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(offset + UInt64(data.count) >= fileSize || isLoading)
            }
            .padding()
        }
        .navigationTitle("十六进制查看")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadMetadata)
        .alert("读取文件失败", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func loadMetadata() {
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            fileSize = UInt64(max(0, values.fileSize ?? 0))
            loadPage()
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            showingError = true
        }
    }

    private func loadPage() {
        isLoading = true
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            try handle.seek(toOffset: offset)
            data = try handle.read(upToCount: pageSize) ?? Data()
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
}
