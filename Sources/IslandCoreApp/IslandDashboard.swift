//
//  IslandDashboard.swift
//  灵动岛 — 液态玻璃配置主界面。
//  GPL-3.0-or-later.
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
        case .iphone14Pro: return "2556 × 1179 · 候选参数"
        case .iphone14ProMax: return "2796 × 1290 · 候选参数"
        case .iphone16Pro: return "2622 × 1206 · 候选参数"
        case .iphone16ProMax: return "2868 × 1320 · 候选参数"
        case .iphoneAir: return "2736 × 1260 · 候选参数"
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
    @Published var accessDetail = "检测范围仅限本应用自己的沙盒。"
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
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("island-access-check-\(UUID().uuidString)")
        do {
            let expected = Data("Island local permission check".utf8)
            try expected.write(to: file, options: .atomic)
            let verified = try Data(contentsOf: file)
            try FileManager.default.removeItem(at: file)
            guard verified == expected else {
                accessStatus = "校验失败"
                accessDetail = "临时文件回读内容不一致。"
                return
            }
            accessStatus = "可读写"
            accessDetail = "临时文件写入、回读和删除均已通过；这不代表拥有系统目录权限。"
        } catch {
            accessStatus = "检测失败"
            accessDetail = error.localizedDescription
        }
    }

    private static func name(for id: String) -> String {
        let names: [String: String] = [
            "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
            "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
            "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13",
            "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max"
        ]
        return names[id] ?? id
    }
}

struct IslandDashboardView: View {
    @StateObject private var model = IslandDashboardModel()
    @AppStorage("islandcore.appearance") private var appearance = "system"
    private let accent = Color(red: 0.43, green: 0.31, blue: 0.96)

    var body: some View {
        NavigationView {
            ZStack {
                background
                ScrollView(.vertical) {
                    VStack(spacing: 18) {
                        hero
                        deviceSummary
                        changeSection
                        backupSection
                        settingsSection
                        footer
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
            }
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
            Text("当前版本已接入设备识别和应用沙盒检测，但尚无经过验证的系统显示配置写入接口。不会伪报启用成功，也不会尝试修改受保护的系统目录。")
        }
    }

    private var background: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            LinearGradient(
                colors: [accent.opacity(0.13), .clear, Color.cyan.opacity(0.08)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Circle()
                .fill(accent.opacity(0.12))
                .frame(width: 250, height: 250)
                .blur(radius: 75)
                .offset(x: 145, y: -260)
            Circle()
                .fill(Color.cyan.opacity(0.10))
                .frame(width: 230, height: 230)
                .blur(radius: 80)
                .offset(x: -150, y: 250)
        }
        .ignoresSafeArea()
    }

    private var hero: some View {
        HStack(spacing: 16) {
            Image("IslandMark")
                .resizable()
                .scaledToFit()
                .frame(width: 66, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(0.45), lineWidth: 1))
                .shadow(color: accent.opacity(0.22), radius: 14, y: 7)

            VStack(alignment: .leading, spacing: 6) {
                Text("灵动岛")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                Text("满血版灵动岛配置中心")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("设备识别  ·  布局管理  ·  安全恢复")
                    .font(.caption2)
                    .foregroundStyle(accent)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: 26)
    }

    private var deviceSummary: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label("设备状态", systemImage: "iphone")
                    .font(.headline)
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(.green).frame(width: 7, height: 7)
                    Text("已识别").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.deviceName).font(.title3.weight(.semibold))
                    Text("\(model.systemVersion)  ·  \(model.deviceIdentifier)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(model.resolution)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                    Text("当前分辨率").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Divider().overlay(.white.opacity(0.35))
            HStack(spacing: 8) {
                Image(systemName: model.accessStatus == "可读写" ? "checkmark.shield.fill" : "lock.shield")
                    .foregroundStyle(model.accessStatus == "可读写" ? .green : .secondary)
                Text("应用沙盒")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(model.accessStatus)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(model.accessStatus == "可读写" ? .green : .secondary)
            }
            Text(model.accessDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(17)
        .glassPanel(cornerRadius: 23)
    }

    private var changeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("01", title: "更改", subtitle: "灵动岛布局与设备适配")
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 12) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 44, height: 44)
                        .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("布局方案").font(.headline)
                        Text(model.selectedProfile.rawValue)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        model.showProfilePicker = true
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.35), in: Circle())
                    }
                    .accessibilityLabel("选择布局方案")
                }
                Text(model.selectedProfile.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    model.showWriteNotice = true
                } label: {
                    HStack {
                        Image(systemName: "wand.and.stars")
                        Text("应用布局配置")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .background(LinearGradient(colors: [accent, Color(red: 0.30, green: 0.55, blue: 0.98)],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                Text("布局方案目前只保存在本应用内，尚未对设备系统生效。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Divider().overlay(.white.opacity(0.35))
                HStack {
                    Label("访问能力检测", systemImage: "lock.shield")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Button("重新检测") { model.checkLocalAccess() }
                        .font(.caption.weight(.semibold))
                }
            }
            .padding(17)
            .glassPanel(cornerRadius: 23)
        }
    }

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("02", title: "备份与恢复", subtitle: "查看记录、校验并恢复文件")
            NavigationLink {
                IslandBackupManagerView()
            } label: {
                HStack(spacing: 13) {
                    Image(systemName: "arrow.clockwise.icloud")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(Color.cyan)
                        .frame(width: 46, height: 46)
                        .background(Color.cyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("备份与恢复中心")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("备份记录 · SHA-256 校验 · 安全恢复")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
                .padding(17)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .glassPanel(cornerRadius: 23)
        }
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("03", title: "应用设置", subtitle: "外观、语言与应用信息")
            NavigationLink {
                IslandAppSettingsView()
            } label: {
                HStack(spacing: 13) {
                    Image(systemName: "gearshape.2.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(Color.orange)
                        .frame(width: 46, height: 46)
                        .background(Color.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("偏好设置")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("主题模式 · 显示语言 · 缓存管理")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
                .padding(17)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .glassPanel(cornerRadius: 23)
        }
    }

    private var footer: some View {
        Text("灵动岛 · 以实际设备能力和用户授权为准")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 3)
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
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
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

    private func sectionHeading(_ number: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .center, spacing: 11) {
            Text(number)
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundStyle(accent)
                .frame(width: 31, height: 31)
                .background(accent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.title3.weight(.bold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

private extension View {
    func glassPanel(cornerRadius: CGFloat) -> some View {
        background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.10)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1
                    )
            }
            .shadow(color: .black.opacity(0.055), radius: 18, y: 8)
    }
}

@objc(IslandDashboardController)
final class IslandDashboardController: UIHostingController<IslandDashboardView> {
    @objc init() { super.init(rootView: IslandDashboardView()) }
    @objc required dynamic init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder, rootView: IslandDashboardView())
    }
}
