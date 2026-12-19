//
//  IslandDashboard.swift
//  灵动岛 — 中文配置主界面。
//  Based on the FullIslandPro interface concepts; GPL-3.0-or-later.
//

import SwiftUI
import UIKit

private enum DashboardIslandProfile: String, CaseIterable, Identifiable {
    case current = "保持当前布局"
    case iphone14Pro = "iPhone 14 Pro"
    case iphone14ProMax = "iPhone 14 Pro Max"
    case iphone16Pro = "iPhone 16 Pro"
    case iphone16ProMax = "iPhone 16 Pro Max"
    case iphoneAir = "iPhone Air"

    var id: String { rawValue }

    var note: String {
        switch self {
        case .current: return "不更改设备当前参数"
        case .iphone14Pro: return "2556 × 1179（候选参数，需设备验证）"
        case .iphone14ProMax: return "2796 × 1290（候选参数，需设备验证）"
        case .iphone16Pro: return "2622 × 1206（候选参数，需设备验证）"
        case .iphone16ProMax: return "2868 × 1320（候选参数，需设备验证）"
        case .iphoneAir: return "2736 × 1260（候选参数，需设备验证）"
        }
    }
}

@MainActor
private final class IslandDashboardModel: ObservableObject {
    @Published var deviceName = "正在识别…"
    @Published var deviceIdentifier = ""
    @Published var systemVersion = UIDevice.current.systemVersion
    @Published var resolution = "—"
    @Published var accessStatus = "尚未检查"
    @Published var accessDetail = "这里只检测应用自身沙盒，不代表系统目录写入权限。"
    @Published var selectedProfile: DashboardIslandProfile = .current
    @Published var showWriteNotice = false
    @Published var showProfilePicker = false

    init() { refreshDevice() }

    func refreshDevice() {
        var value = utsname()
        uname(&value)
        let identifier = withUnsafePointer(to: &value.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        deviceIdentifier = identifier
        deviceName = Self.name(for: identifier)
        let bounds = UIScreen.main.nativeBounds
        resolution = "\(Int(max(bounds.width, bounds.height))) × \(Int(min(bounds.width, bounds.height)))"
    }

    func checkLocalAccess() {
        let folder = FileManager.default.temporaryDirectory
        let file = folder.appendingPathComponent("island-access-check-\(UUID().uuidString)")
        do {
            try Data("Island local permission check".utf8).write(to: file, options: .atomic)
            let verified = try Data(contentsOf: file)
            try FileManager.default.removeItem(at: file)
            guard verified == Data("Island local permission check".utf8) else {
                accessStatus = "校验失败"
                accessDetail = "应用沙盒测试文件回读内容不一致。"
                return
            }
            accessStatus = "应用沙盒可读写"
            accessDetail = "已完成临时文件写入、回读和删除。此结果不代表可写入 iOS 系统配置。"
        } catch {
            accessStatus = "应用沙盒检测失败"
            accessDetail = error.localizedDescription
        }
    }

    private static func name(for id: String) -> String {
        let names: [String: String] = [
            "iPhone13,1": "iPhone 12 mini",
            "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro",
            "iPhone13,4": "iPhone 12 Pro Max",
            "iPhone14,4": "iPhone 13 mini",
            "iPhone14,5": "iPhone 13",
            "iPhone14,2": "iPhone 13 Pro",
            "iPhone14,3": "iPhone 13 Pro Max"
        ]
        return names[id] ?? id
    }
}

struct IslandDashboardView: View {
    @StateObject private var model = IslandDashboardModel()
    @AppStorage("islandcore.appearance") private var appearance = "system"
    private let accent = Color(red: 0.48, green: 0.30, blue: 0.95)

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    deviceCard
                    layoutCard
                    accessCard
                    fileManagerCard
                    backupCard
                    settingsCard
                    footer
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("灵动岛")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .tint(accent)
        .preferredColorScheme(appearance == "light" ? .light : (appearance == "dark" ? .dark : nil))
        .sheet(isPresented: $model.showProfilePicker) { profilePicker }
        .alert("系统配置写入尚未接通", isPresented: $model.showWriteNotice) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("当前版本已接入设备识别和应用沙盒检测，但尚无经过验证的系统显示配置写入接口。为避免损坏系统文件，不会伪报启用成功，也不会尝试修改受保护的系统目录。")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("灵动岛")
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.75))
                    Text("满血版灵动岛")
                        .font(.title.bold())
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "capsule.portrait.fill")
                    .font(.system(size: 42, weight: .medium))
                    .foregroundStyle(.white)
            }
            Text("设备识别 · 布局方案 · 安全检测")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [accent, Color(red: 0.22, green: 0.16, blue: 0.48)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("设备信息", icon: "iphone")
            infoRow("设备型号", model.deviceName)
            infoRow("设备标识", model.deviceIdentifier)
            infoRow("系统版本", model.systemVersion)
            infoRow("当前分辨率", model.resolution)
            infoRow("硬件灵动岛", model.deviceIdentifier.hasPrefix("iPhone15,") || model.deviceIdentifier.hasPrefix("iPhone16,") || model.deviceIdentifier.hasPrefix("iPhone17,") || model.deviceIdentifier.hasPrefix("iPhone18,") ? "原生灵动岛机型" : "无原生灵动岛")
        }
        .islandCard()
    }

    private var layoutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("布局配置", icon: "slider.horizontal.3")
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.selectedProfile.rawValue).font(.headline)
                    Text(model.selectedProfile.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.showProfilePicker = true }
            Button {
                model.showWriteNotice = true
            } label: {
                Label("应用布局配置", systemImage: "capsule.portrait")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Text("选择布局仅保存本应用内的方案；尚未对设备系统生效。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .islandCard()
    }

    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("访问能力检测", icon: "lock.shield")
            HStack {
                Text("本机文件访问")
                Spacer()
                Text(model.accessStatus)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(model.accessStatus == "应用沙盒可读写" ? .green : .secondary)
            }
            Text(model.accessDetail).font(.caption).foregroundStyle(.secondary)
            Button {
                model.checkLocalAccess()
            } label: {
                Label("检查访问权限", systemImage: "checkmark.shield")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .islandCard()
    }

    private var fileManagerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("文件管理", icon: "folder")
            Text("导入文件、新建文本、查看内容，并在应用授权目录内安全保存。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink {
                IslandFileManagerView()
            } label: {
                Label("打开文件管理器", systemImage: "folder.badge.gearshape")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .islandCard()
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("备份与恢复", icon: "arrow.clockwise.icloud")
            NavigationLink {
                IslandBackupManagerView()
            } label: {
                Label("查看备份记录与恢复", systemImage: "clock.arrow.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Text("写入前备份、SHA-256 校验、写入后回读和失败回滚，是配置保存必须通过的安全步骤。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("目前尚未连接系统配置文件提供方，因此此处不会显示虚假的备份记录。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .islandCard()
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("应用设置", icon: "gearshape")
            Text("管理主题外观、应用缓存，并查看版本和设备信息。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink {
                IslandAppSettingsView()
            } label: {
                Label("打开应用设置", systemImage: "slider.horizontal.3")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .islandCard()
    }

    private var footer: some View {
        Text("灵动岛配置中心 · 设备信息、布局管理与安全备份。系统访问范围以实际授权和检测结果为准。")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private var profilePicker: some View {
        NavigationView {
            List {
                ForEach(DashboardIslandProfile.allCases) { profile in
                    Button {
                        model.selectedProfile = profile
                        model.showProfilePicker = false
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(profile.rawValue).foregroundStyle(.primary)
                                Text(profile.note).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.selectedProfile == profile {
                                Image(systemName: "checkmark").foregroundStyle(accent)
                            }
                        }
                    }
                }
            }
            .navigationTitle("选择布局方案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { model.showProfilePicker = false }
                }
            }
        }
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon).font(.headline)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}

private extension View {
    func islandCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

@objc(IslandDashboardController)
final class IslandDashboardController: UIHostingController<IslandDashboardView> {
    @objc init() {
        super.init(rootView: IslandDashboardView())
    }

    @objc required dynamic init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder, rootView: IslandDashboardView())
    }
}
