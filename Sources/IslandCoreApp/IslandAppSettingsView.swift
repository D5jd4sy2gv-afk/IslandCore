import SwiftUI

struct IslandAppSettingsView: View {
    @AppStorage("islandcore.appearance") private var appearance = "system"
    @AppStorage("islandcore.language") private var language = "system"
    @State private var cacheBytes: Int64 = 0
    @State private var notice: String?
    @State private var showNotice = false

    var body: some View {
        List {
            Section("语言 / Language") {
                Picker("显示语言 / Display Language", selection: $language) {
                    Text("跟随系统 / System").tag("system")
                    Text("简体中文").tag("zh-Hans")
                    Text("English").tag("en")
                }
            }
            Section("外观") {
                Picker("主题", selection: $appearance) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }
                .pickerStyle(.segmented)
            }
            Section("缓存管理") {
                LabeledContent("缓存占用", value: ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file))
                Button(role: .destructive) {
                    clearCache()
                } label: {
                    Label("清理应用缓存", systemImage: "trash")
                }
                Text("只清理系统分配给本 App 的 Caches 目录，不会删除文档、授权书签或备份。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("应用信息") {
                LabeledContent("应用名称", value: "灵动岛")
                LabeledContent("版本", value: version)
                LabeledContent("构建号", value: build)
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "未知")
                LabeledContent("iOS", value: UIDevice.current.systemVersion)
                LabeledContent("设备", value: UIDevice.current.model)
            }
            Section {
                Text("系统配置修改仍以公开 API 和用户明确授权为边界。主题设置只影响本 App；清理缓存不会触碰系统目录。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("应用设置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refreshCache)
        .alert("缓存管理", isPresented: $showNotice) {
            Button("好", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "未设置"
    }
    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "未设置"
    }

    private func cacheDirectory() -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    private func measure(_ url: URL) -> Int64 {
        guard let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let item as URL in items {
            total += Int64((try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    private func refreshCache() {
        cacheBytes = measure(cacheDirectory())
    }

    private func clearCache() {
        let root = cacheDirectory()
        do {
            let items = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            for item in items { try FileManager.default.removeItem(at: item) }
            refreshCache()
            notice = "已清理应用缓存。文档和备份未受影响。"
        } catch {
            refreshCache()
            notice = "清理失败：\(error.localizedDescription)"
        }
        showNotice = true
    }
}
