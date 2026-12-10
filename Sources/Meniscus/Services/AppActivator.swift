import AppKit
import ApplicationServices
import MeniscusCore

@MainActor
enum AppActivator {
    static func copyNoticeBody(_ notice: NoticeEvent) {
        let text = notice.body.isEmpty ? notice.title : "\(notice.title)\n\(notice.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func openTargetApp(for notice: NoticeEvent) {
        if let bundleId = notice.bundleId, !bundleId.isEmpty {
            if raiseOrReopenApp(bundleIdentifier: bundleId) {
                return
            }
        }

        // Fallback heuristics by sourceId
        let candidateBundleIds: [String]
        switch notice.sourceId.lowercased() {
        case "wechat":
            candidateBundleIds = ["com.tencent.xinWeChat"]
        case "feishu", "lark":
            candidateBundleIds = ["com.electron.lark", "com.bytedance.lark"]
        case "t3", "t3-code":
            candidateBundleIds = ["com.t3tools.t3code"]
        case "agy", "antigravity":
            candidateBundleIds = ["com.google.antigravity", "com.mitchellh.ghostty", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.microsoft.VSCode", "com.apple.Terminal"]
        case "codex":
            candidateBundleIds = ["com.openai.codex", "com.t3tools.t3code", "com.mitchellh.ghostty", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.microsoft.VSCode", "com.apple.Terminal"]
        default:
            candidateBundleIds = []
        }

        for bid in candidateBundleIds {
            if raiseOrReopenApp(bundleIdentifier: bid) {
                return
            }
        }
    }

    /// Reliably restores a target macOS app from all 4 states:
    /// occluded behind other windows, hidden (Cmd+H), minimized to Dock (yellow button), or window-closed (red button).
    static func raiseOrReopenApp(bundleIdentifier: String) -> Bool {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first
        let appURL = running?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
        guard running != nil || appURL != nil else { return false }

        if let running {
            // 1. Un-hide if hidden via Cmd+H
            if running.isHidden {
                running.unhide()
            }

            // 2. Deminiaturize any Dock-minimized windows (yellow button) via Accessibility API
            if AXIsProcessTrusted() {
                let appElem = AXUIElementCreateApplication(running.processIdentifier)
                var windowsRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(appElem, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                   let windows = windowsRef as? [AXUIElement] {
                    var unminimizedAny = false
                    for win in windows {
                        var minRef: CFTypeRef?
                        if AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute as CFString, &minRef) == .success,
                           let isMinimized = minRef as? Bool, isMinimized {
                            AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                            unminimizedAny = true
                        }
                        AXUIElementPerformAction(win, kAXRaiseAction as CFString)
                    }
                    if unminimizedAny {
                        running.activate(options: [.activateAllWindows])
                    }
                }
            }
        }

        // 3. Trigger standard Dock-click reopen (handles red-button closed windows like WeChat staying in menu bar)
        if let appURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in }
        }

        // 4. Final frontmost activation
        running?.activate(options: [.activateAllWindows])
        return true
    }
}
