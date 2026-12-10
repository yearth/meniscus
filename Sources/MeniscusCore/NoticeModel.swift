import Foundation

public enum NoticeLevel: String, Sendable, Codable, CaseIterable {
    /// Quiet text-only swap without ripple or glow.
    case plain
    /// Liquid ripple + two-flash backlight glow for ~3.5s.
    case flash
    /// High-priority persistent glow/ripple replay until viewed or timed out (e.g. approval / question).
    case persistent
}

public enum NoticeCategory: String, Sendable, Codable {
    case message
    case task
    case success
    case warning
    case error
    case info
}

/// What the island rests as on non-notch displays when no notification is active.
public enum IdleAppearance: String, Sendable, Codable, CaseIterable {
    /// Quiet black notch anchored at top center.
    case notch
    /// Collapses into a 4pt indicator bar after idle timeout.
    case indicator
    /// Slides completely out of view after idle timeout until a notice arrives.
    case hidden

    public var displayName: String {
        switch self {
        case .notch: return "安静虚拟刘海"
        case .indicator: return "闲置收为细指示条"
        case .hidden: return "闲置自动隐藏"
        }
    }
}

/// Pixel-art idle companion rendered inside the collapsed notch.
public enum PixelMascotStyle: String, Sendable, Codable, CaseIterable {
    case ripple
    case jellyfish
    case clawd
    case none

    public var displayName: String {
        switch self {
        case .ripple: return "弯液面点阵波纹"
        case .jellyfish: return "像素小水母"
        case .clawd: return "像素小爪精灵"
        case .none: return "仅文字微标（无动画）"
        }
    }
}

/// Wire payload accepted by Unix Domain Socket and `meniscus-notify` CLI.
public struct NoticePayload: Sendable, Codable, Equatable {
    public var sourceId: String
    public var sourceName: String
    public var title: String
    public var body: String
    public var level: NoticeLevel
    public var category: NoticeCategory
    public var accentHex: String?
    public var bundleId: String?
    public var conversationKey: String?
    public var symbolName: String?

    public init(
        sourceId: String,
        sourceName: String,
        title: String,
        body: String = "",
        level: NoticeLevel = .flash,
        category: NoticeCategory = .info,
        accentHex: String? = nil,
        bundleId: String? = nil,
        conversationKey: String? = nil,
        symbolName: String? = nil
    ) {
        self.sourceId = sourceId
        self.sourceName = sourceName
        self.title = title
        self.body = body
        self.level = level
        self.category = category
        self.accentHex = accentHex
        self.bundleId = bundleId
        self.conversationKey = conversationKey
        self.symbolName = symbolName
    }
}

public struct NoticeEvent: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let sourceId: String
    public let sourceName: String
    public var title: String
    public var body: String
    public var level: NoticeLevel
    public var category: NoticeCategory
    public let accentHex: String
    public let bundleId: String?
    public let conversationKey: String?
    public let symbolName: String
    public var receivedAt: Date
    public var unread: Bool
    public var count: Int

    public init(
        id: UUID = UUID(),
        sourceId: String,
        sourceName: String,
        title: String,
        body: String = "",
        level: NoticeLevel = .flash,
        category: NoticeCategory = .info,
        accentHex: String = "#F0F3F8",
        bundleId: String? = nil,
        conversationKey: String? = nil,
        symbolName: String = "bell.fill",
        receivedAt: Date = Date(),
        unread: Bool = true,
        count: Int = 1
    ) {
        self.id = id
        self.sourceId = sourceId
        self.sourceName = sourceName
        self.title = title
        self.body = body
        self.level = level
        self.category = category
        self.accentHex = accentHex
        self.bundleId = bundleId
        self.conversationKey = conversationKey
        self.symbolName = symbolName
        self.receivedAt = receivedAt
        self.unread = unread
        self.count = count
    }

    public static func defaultAccent(for sourceId: String, category: NoticeCategory) -> String {
        switch category {
        case .success: return "#34D399"
        case .warning: return "#F59E0B"
        case .error: return "#F87171"
        default: break
        }
        switch sourceId.lowercased() {
        case "codex": return "#60A5FA"
        case "wechat": return "#22C55E"
        case "feishu", "lark": return "#38BDF8"
        case "t3", "t3-code": return "#D4D4D8"
        case "agy", "antigravity": return "#818CF8"
        default: return "#F0F3F8"
        }
    }

    public static func defaultSymbol(for sourceId: String, category: NoticeCategory) -> String {
        switch sourceId.lowercased() {
        case "codex":
            switch category {
            case .warning: return "hand.raised.fill"
            case .success: return "checkmark.circle.fill"
            case .error: return "exclamationmark.triangle.fill"
            default: return "terminal.fill"
            }
        case "wechat": return "message.fill"
        case "feishu", "lark": return "paperplane.fill"
        case "t3", "t3-code": return "sparkles"
        case "agy", "antigravity": return "arrow.up.circle.fill"
        default: return "bell.fill"
        }
    }
}

public enum MeniscusPaths {
    public static var socketPath: String {
        let uid = getuid()
        return "/tmp/meniscus-\(uid).sock"
    }
}
