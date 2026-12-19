import SwiftUI
import UIKit

@main
struct IslandCoreApp: App {
    var body: some Scene {
        WindowGroup { IslandDashboardView() }
    }
}

enum IslandProfile: String, CaseIterable, Identifiable {
    case current = "保持当前布局"
    case iphone14Pro = "iPhone 14 Pro"
    case iphone14ProMax = "iPhone 14 Pro Max"
    case iphone16Pro = "iPhone 16 Pro"
    case iphone16ProMax = "iPhone 16 Pro Max"
    case iphoneAir = "iPhone Air"

    var id: String { rawValue }

    // Values are user-provided candidate display profiles, not verified iOS system modes.
    var resolution: String {
        switch self {
        case .current: return "保持设备当前参数"
        case .iphone14Pro: return "2556 × 1179（待核实）"
        case .iphone14ProMax: return "2796 × 1290（待核实）"
        case .iphone16Pro: return "2622 × 1206"
        case .iphone16ProMax: return "2868 × 1320（待核实）"
        case .iphoneAir: return "2736 × 1260（待核实）"
        }
    }

    var needsExplicitConfirmation: Bool { self != .current }
}

struct DeviceSnapshot {
    let model: String
    let systemVersion: String
    let isWithinRequestedOSRange: Bool
    let currentResolution: String
    let currentIsland: String

    static func read() -> DeviceSnapshot {
        var system = utsname()
        uname(&system)
        let mirror = Mirror(reflecting: system.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
        let version = UIDevice.current.systemVersion
        let bounds = UIScreen.main.nativeBounds
        let width = Int(min(bounds.width, bounds.height))
        let height = Int(max(bounds.width, bounds.height))
        return DeviceSnapshot(
            model: Self.displayName(for: identifier),
            systemVersion: version,
            isWithinRequestedOSRange: Self.isRequestedVersion(version),
            currentResolution: "\\(height) × \\(width)",
            currentIsland: Self.islandDescription(for: identifier)
        )
    }

    private static func islandDescription(for identifier: String) -> String {
        // Hardware-family identification only. A software-forced layout cannot
        // be reliably inferred from the model identifier alone.
        let nativeIslandPrefixes = ["iPhone15,", "iPhone16,", "iPhone17,", "iPhone18,"]
        if nativeIslandPrefixes.contains(where: { identifier.hasPrefix($0) }) {
            return "原生灵动岛"
        }
        return "无"
    }

    private static func displayName(for identifier: String) -> String {
        // Common models; unknown identifiers remain visible for accurate diagnosis.
        let known: [String: String] = [
            "iPhone13,2": "iPhone 12",
            "iPhone13,1": "iPhone 12 mini",
            "iPhone13,3": "iPhone 12 Pro",
            "iPhone13,4": "iPhone 12 Pro Max",
            "iPhone14,5": "iPhone 13",
            "iPhone14,2": "iPhone 13 Pro",
            "iPhone14,3": "iPhone 13 Pro Max",
            "iPhone14,4": "iPhone 13 mini"
        ]
        return known[identifier] ?? identifier
    }

    private static func isRequestedVersion(_ version: String) -> Bool {
        let parts = version.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else { return false }
        // Public iOS version strings do not reliably expose every beta build identifier.
        // This is only a coarse major/minor check, not a compatibility certification.
        return parts[0] == 27 && (0...3).contains(parts[1])
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var device = DeviceSnapshot.read()
    @Published var appContainerWritable = false
    @Published var systemConfigWritable = false
    @Published var permissionChecked = false
    @Published var selectedProfile: IslandProfile = .current
    @Published var showLayoutPicker = false
    @Published var showProfileConfirmation = false
    @Published var showCompletion = false
    @Published var showUnavailableAlert = false

    func checkPermissions() {
        // This verifies only the app's own sandbox. It does not imply access to /Library.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("islandcore-permission-check")
        do {
            try Data("test".utf8).write(to: url, options: .atomic)
            try FileManager.default.removeItem(at: url)
            appContainerWritable = true
        } catch {
            appContainerWritable = false
        }
        // No verified, supported mechanism is included for writing system display preferences.
        systemConfigWritable = false
        permissionChecked = true
    }

    func beginEnableFlow() {
        guard permissionChecked, systemConfigWritable else {
            showUnavailableAlert = true
            return
        }
        if selectedProfile.needsExplicitConfirmation {
            showProfileConfirmation = true
        } else {
            showCompletion = true
        }
    }
}

struct HomeView: View {
    @StateObject private var model = AppModel()
    private let ink = Color(red: 0.72, green: 0.22, blue: 0.98)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    deviceCard
                    islandCard
                    if model.permissionChecked {
                        permissionSummary
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("灵动岛")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $model.showLayoutPicker) { layoutPicker }
            .sheet(isPresented: $model.showProfileConfirmation) { profileConfirmation }
            .alert("系统修改暂不可用", isPresented: $model.showUnavailableAlert) {
                Button("知道了", role: .cancel) { }
            } message: {
                Text("当前版本仅完成设备识别和应用沙盒权限检测。尚未验证可用的系统级写入机制，因此不会伪报修改成功，也不会触碰系统配置文件。")
            }
            .alert("已修改，请记住手动重启", isPresented: $model.showCompletion) {
                Button("确认", role: .cancel) { }
            } message: {
                Text("此提示仅在未来接入并验证真实修改模块后使用。当前原型不会修改系统，也不会要求重启。")
            }
        }
        .tint(ink)
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("设备信息", systemImage: "iphone")
                .font(.headline)
            infoRow("设备型号", model.device.model)
            infoRow("系统版本", model.device.systemVersion)
            infoRow("版本范围", model.device.isWithinRequestedOSRange ? "落入目标版本号范围（仍需逐构建验证）" : "不在目标版本号范围")
            infoRow("当前设备分辨率", model.device.currentResolution)
            infoRow("当前灵动岛", model.device.currentIsland)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var islandCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("满血版灵动岛", systemImage: "capsule.portrait")
                .font(.headline)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("灵动岛")
                        .font(.title2.bold())
                    Text(model.selectedProfile.rawValue)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "capsule.portrait.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(ink)
            }
            Button {
                model.checkPermissions()
            } label: {
                Label("检查访问权限", systemImage: "lock.shield")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button {
                model.showLayoutPicker = true
            } label: {
                Text("强制启用满血灵动岛")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.permissionChecked)
            Text(model.permissionChecked ? "应用沙盒已检测；系统级写入权限不可用。" : "请先检查访问权限。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var permissionSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("权限检查结果", systemImage: "checkmark.shield")
                .font(.headline)
            infoRow("应用自身目录读写", model.appContainerWritable ? "通过" : "未通过")
            infoRow("系统配置写入", "不可用（未接入授权模块）")
            Text("证书签名或 LiveContainer 本身不会自动授予系统目录写入权限。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var layoutPicker: some View {
        NavigationStack {
            List {
                ForEach(IslandProfile.allCases) { profile in
                    Button {
                        model.selectedProfile = profile
                        model.showLayoutPicker = false
                        if profile.needsExplicitConfirmation {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                model.showProfileConfirmation = true
                            }
                        } else {
                            model.showCompletion = true
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(profile.rawValue).foregroundStyle(.primary)
                                Text(profile.resolution).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.selectedProfile == profile {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(ink)
                            }
                        }
                    }
                }
            }
            .navigationTitle("灵动岛布局")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("取消") { model.showLayoutPicker = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var profileConfirmation: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "capsule.portrait.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(ink)
                Text(model.selectedProfile.rawValue)
                    .font(.title.bold())
                Text("目标参数：\(model.selectedProfile.resolution)")
                    .font(.headline)
                Text("该参数属于候选布局资料，尚未证明适用于当前设备。正式修改前必须通过设备兼容性验证并备份原始配置。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
                Button("确认修改") {
                    model.showProfileConfirmation = false
                    model.showUnavailableAlert = true
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
            }
            .padding(24)
            .navigationTitle("确认修改布局")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("取消") { model.showProfileConfirmation = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
