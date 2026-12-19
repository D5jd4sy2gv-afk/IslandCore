import SwiftUI
import CryptoKit

/// Safe single-byte hex editor. Intended for files the app can legitimately write.
struct IslandHexEditorView: View {
    let url: URL
    @State private var offsetText = "0"
    @State private var byteText = "00"
    @State private var status = "输入偏移量和两位十六进制字节"
    @State private var busy = false

    var body: some View {
        Form {
            Section("目标文件") {
                LabeledContent("文件", value: url.lastPathComponent)
                LabeledContent("大小", value: fileSizeText)
            }
            Section("修改一个字节") {
                TextField("偏移量（十进制或 0x 开头）", text: $offsetText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("新字节（00–FF）", text: $byteText)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                Button {
                    saveByte()
                } label: {
                    if busy { ProgressView() }
                    else { Label("备份并写入字节", systemImage: "square.and.arrow.down") }
                }
                .disabled(busy)
            }
            Section("安全状态") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Text("保存前会在 App 私有目录备份原文件；写入后会回读校验。仅对当前 App 已获写入授权的文件有效。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("十六进制编辑")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var fileSizeText: String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private func parsedOffset() -> Int? {
        let value = offsetText.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("0x") {
            return Int(value.dropFirst(2), radix: 16)
        }
        return Int(value)
    }

    private func saveByte() {
        guard let offset = parsedOffset(), offset >= 0,
              byteText.count == 2, let byte = UInt8(byteText, radix: 16) else {
            status = "偏移量或字节格式无效。"
            return
        }
        busy = true
        defer { busy = false }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            var data = try Data(contentsOf: url, options: .mappedIfSafe)
            guard data.count <= 16 * 1024 * 1024 else {
                status = "文件超过 16 MiB 安全编辑上限，请使用其他专用工具。"
                return
            }
            guard offset < data.count else {
                status = "偏移量超出文件范围。"
                return
            }
            let backupRoot = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("IslandCoreBackups/HexEdits", isDirectory: true)
            try FileManager.default.createDirectory(at: backupRoot, withIntermediateDirectories: true)
            let backup = backupRoot.appendingPathComponent("\(UUID().uuidString).backup")
            try data.write(to: backup, options: .atomic)
            let oldHash = Self.sha256(data)
            data[offset] = byte
            do {
                try data.write(to: url, options: .atomic)
                let verified = try Data(contentsOf: url)
                guard Self.sha256(verified) == Self.sha256(data), verified[offset] == byte else {
                    try? Data(contentsOf: backup).write(to: url, options: .atomic)
                    throw EditorError.verification
                }
                status = "写入并回读验证成功。原文件备份：\(backup.lastPathComponent)（SHA-256：\(oldHash.prefix(12))…）"
            } catch {
                if let original = try? Data(contentsOf: backup) {
                    try? original.write(to: url, options: .atomic)
                }
                throw error
            }
        } catch {
            status = "写入失败：\(error.localizedDescription)"
        }
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private enum EditorError: LocalizedError {
        case verification
        var errorDescription: String? { "写入后回读校验失败，已尝试恢复备份。" }
    }
}
