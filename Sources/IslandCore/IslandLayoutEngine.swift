import Foundation
public enum IslandLayoutProfile: String, CaseIterable, Codable, Identifiable {
    case keepCurrent = "保持当前布局"
    case iphone14Pro = "iPhone 14 Pro"
    case iphone14ProMax = "iPhone 14 Pro Max"
    case iphone16Pro = "iPhone 16 Pro"
    case iphone16ProMax = "iPhone 16 Pro Max"
    case iphoneAir = "iPhone Air"
    public var id: String { rawValue }
    public var pixelSize: (width: Int, height: Int)? {
        switch self {
        case .keepCurrent: return nil
        case .iphone14Pro: return (1179, 2556)
        case .iphone14ProMax: return (1290, 2796)
        case .iphone16Pro: return (1206, 2622)
        case .iphone16ProMax: return (1320, 2868)
        case .iphoneAir: return (1260, 2736)
        }
    }
}
public struct IslandLayoutPlan {
    public let profile: IslandLayoutProfile
    public let pixelSize: (width: Int, height: Int)?
    public let note: String
}
public enum IslandLayoutEngine {
    public static func plan(for profile: IslandLayoutProfile) -> IslandLayoutPlan {
        IslandLayoutPlan(profile: profile, pixelSize: profile.pixelSize,
                         note: "这里只生成布局参数方案，不代表系统分辨率或状态栏已修改。")
    }
}
