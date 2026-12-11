import Foundation
import MeniscusCore

public enum ControlPanelTab: String, CaseIterable, Identifiable, Sendable {
    case sources
    case appearance
    case general

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sources: return "接入源"
        case .appearance: return "外观"
        case .general: return "通用"
        }
    }

    public var subtitle: String {
        switch self {
        case .sources: return "选择接入灵动岛的 AI Agent、消息与媒体来源。"
        case .appearance: return "自定义灵动岛的材质主题、闲置形态与顶部菜单栏显示。"
        case .general: return "系统权限、快捷键与调试通知工具。"
        }
    }

    public var symbolName: String {
        switch self {
        case .sources: return "dot.radiowaves.left.and.right"
        case .appearance: return "paintbrush.fill"
        case .general: return "gearshape.fill"
        }
    }
}

/// Live reactive state backing the native Meniscus Control Panel window.
/// Bridges `IslandController`, background `NoticeSource`s, hook managers, and app-level actions.
@MainActor
@Observable
final class ControlPanelStore {
    let controller: IslandController

    var selectedTab: ControlPanelTab = .sources

    var showMenuBarIcon: Bool {
        didSet {
            guard showMenuBarIcon != oldValue else { return }
            UserDefaults.standard.set(showMenuBarIcon, forKey: "meniscus.showMenuBarIcon")
            onShowMenuBarIconChanged?(showMenuBarIcon)
        }
    }

    // Live source & system status snapshots refreshed on open/activation/toggle
    var t3Enabled: Bool = true
    var t3Summary: String = "待机中"

    var wechatEnabled: Bool = true
    var wechatSummary: String = "待机中"

    var nowPlayingEnabled: Bool = true
    var nowPlayingSummary: String = "待机中"
    var mediaControlInstalled: Bool = true

    var codexStatus: CodexHookManager.Status = .notDetected
    var agyStatus: AntigravityHookManager.Status = .notDetected

    var accessibilityTrusted: Bool = false

    let appVersion: String

    // AppDelegate action hooks
    var onShowMenuBarIconChanged: ((Bool) -> Void)?
    var onSetWatchedSourceEnabled: ((String, Bool) -> Void)?
    var onSetNowPlayingEnabled: ((Bool) -> Void)?
    var onInstallCodexHooks: (() -> Void)?
    var onUninstallCodexHooks: (() -> Void)?
    var onInstallAgyHooks: (() -> Void)?
    var onUninstallAgyHooks: (() -> Void)?
    var onRequestAccessibility: (() -> Void)?
    var onRefreshSnapshot: (() -> Void)?
    var onQuitApp: (() -> Void)?

    init(controller: IslandController) {
        self.controller = controller
        if UserDefaults.standard.object(forKey: "meniscus.showMenuBarIcon") != nil {
            self.showMenuBarIcon = UserDefaults.standard.bool(forKey: "meniscus.showMenuBarIcon")
        } else {
            self.showMenuBarIcon = true
        }
        self.appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.1.0"
    }

    var connectedSourceCount: Int {
        var count = 0
        if t3Enabled { count += 1 }
        if codexStatus == .installed { count += 1 }
        if agyStatus == .installed { count += 1 }
        if wechatEnabled { count += 1 }
        if nowPlayingEnabled && mediaControlInstalled { count += 1 }
        return count
    }

    func refresh() {
        onRefreshSnapshot?()
    }
}
