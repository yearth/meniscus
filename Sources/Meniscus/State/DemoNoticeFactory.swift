import MeniscusCore

enum DemoNoticeFactory {
    static func payload(for kind: String) -> NoticePayload {
        switch kind {
        case "t3-done":
            return NoticePayload(
                sourceId: "t3",
                sourceName: "T3 Code",
                title: "Meniscus 架构联调",
                body: "本轮任务已完成，所有 20 项自检与签名校验全部通过。",
                level: .flash,
                category: .success,
                accentHex: "#D4D4D8",
                bundleId: "com.t3tools.t3code",
                conversationKey: "t3-demo-thread",
                symbolName: "sparkles"
            )
        case "agy-done":
            return NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 本轮完成 · agent-space",
                body: "已完成：接入 Antigravity 与 Codex 通知钩子并通过自检",
                level: .flash,
                category: .success,
                accentHex: "#818CF8",
                conversationKey: "agy-demo-session",
                symbolName: "arrow.up.circle.fill"
            )
        case "codex-done":
            return NoticePayload(
                sourceId: "codex",
                sourceName: "Codex",
                title: "Codex 本轮任务已完成",
                body: "已修复测试并通过全部 14 项检查，耗时 18s",
                level: .flash,
                category: .success,
                accentHex: "#34D399",
                bundleId: "com.apple.Terminal",
                conversationKey: "codex-demo-session"
            )
        case "codex-approval":
            return NoticePayload(
                sourceId: "codex",
                sourceName: "Codex",
                title: "Codex 等待审批",
                body: "请求执行命令：swift test --filter MotionCurvesTests",
                level: .persistent,
                category: .warning,
                accentHex: "#F59E0B",
                bundleId: "com.apple.Terminal",
                conversationKey: "codex-demo-approval"
            )
        case "wechat":
            return NoticePayload(
                sourceId: "wechat",
                sourceName: "微信",
                title: "产品讨论群",
                body: "林明：新版灵动岛的液态波纹效果挺丝滑的，今晚发个测试包？",
                level: .flash,
                category: .message,
                accentHex: "#22C55E",
                bundleId: "com.tencent.xinWeChat",
                conversationKey: "wechat-产品讨论群"
            )
        default:
            return NoticePayload(
                sourceId: "meniscus",
                sourceName: "Meniscus",
                title: "弯液面动效测试",
                body: "对称高斯波纹 + 双层两闪背光 + 0.32% 微过冲",
                level: .flash,
                category: .info,
                accentHex: "#60A5FA"
            )
        }
    }
}
