import Foundation
import MeniscusCore

/// Extensible protocol for any notification source feeding Meniscus.
/// Adding T3, Feishu, Claude Code, IMAP mail, etc. only requires conforming to this protocol
/// or pushing JSON over the Unix Domain Socket (`meniscus-notify`).
@MainActor
public protocol NoticeSource: AnyObject {
    var id: String { get }
    var displayName: String { get }
    var isEnabled: Bool { get set }
    var diagnosticSummary: String { get }
    var menuTitlePrefix: String { get }
    func start(sink: @escaping @MainActor (NoticePayload) -> Void)
    func stop()
}

public extension NoticeSource {
    var diagnosticSummary: String { isEnabled ? "运行中" : "已关闭" }
    var menuTitlePrefix: String { "\(displayName)监听" }
}

/// Declarative profile for watching a native macOS app via Accessibility banner + Dock badge fallback.
/// Future apps like Feishu/Lark can be added simply by appending another `AppWatchProfile`.
public struct AppWatchProfile: Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let bundleIds: [String]
    public let matchKeywords: [String]
    public let accentHex: String
    public let symbolName: String

    public init(
        id: String,
        displayName: String,
        bundleIds: [String],
        matchKeywords: [String],
        accentHex: String,
        symbolName: String
    ) {
        self.id = id
        self.displayName = displayName
        self.bundleIds = bundleIds
        self.matchKeywords = matchKeywords
        self.accentHex = accentHex
        self.symbolName = symbolName
    }

    public static let wechat = AppWatchProfile(
        id: "wechat",
        displayName: "微信",
        bundleIds: ["com.tencent.xinWeChat"],
        matchKeywords: ["微信", "WeChat"],
        accentHex: "#22C55E",
        symbolName: "message.fill"
    )

    // Reserved example for future expansion:
    // public static let feishu = AppWatchProfile(
    //     id: "feishu",
    //     displayName: "飞书",
    //     bundleIds: ["com.electron.lark", "com.bytedance.lark"],
    //     matchKeywords: ["飞书", "Feishu", "Lark"],
    //     accentHex: "#38BDF8",
    //     symbolName: "paperplane.fill"
    // )
}
