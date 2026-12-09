import AppKit
import ApplicationServices
import Foundation
import MeniscusCore

/// Reusable macOS notification watcher for apps without public hook APIs (WeChat today, Feishu/Lark tomorrow).
/// Strategy:
/// 1) Primary: Observe macOS NotificationCenter banner windows via Accessibility API to extract sender + preview.
/// 2) Fallback: Poll Dock icon `AXStatusLabel` badge count; if unread increases and no banner text arrived within 2s,
///    emit a reliable fallback notice ("微信 · 有 N 条新消息"). Never touches target app memory or files.
@MainActor
final class MacAppNoticeSource: NoticeSource {
    let profile: AppWatchProfile
    var id: String { profile.id }
    var displayName: String { profile.displayName }
    var menuTitlePrefix: String { "\(profile.displayName)通知监听" }
    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "meniscus.source.\(profile.id).enabled")
            if isEnabled {
                if let sink { start(sink: sink) }
            } else {
                stop()
            }
        }
    }

    private var sink: (@MainActor (NoticePayload) -> Void)?
    private var pollTask: Task<Void, Never>?
    private var lastBadgeCount: Int?
    private var lastBannerFingerprint: String = ""
    private var lastBannerDate: Date = .distantPast
    public private(set) var diagnosticSummary: String = "等待检测"

    init(profile: AppWatchProfile) {
        self.profile = profile
        let key = "meniscus.source.\(profile.id).enabled"
        if UserDefaults.standard.object(forKey: key) != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: key)
        } else {
            self.isEnabled = true
        }
    }

    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func promptAccessibilityPermission() {
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    func start(sink: @escaping @MainActor (NoticePayload) -> Void) {
        self.sink = sink
        guard isEnabled else {
            diagnosticSummary = "已关闭"
            return
        }
        pollTask?.cancel()
        if AXIsProcessTrusted() {
            let initial = max(readDockBadgeCount() ?? -1, readMenuBarBadgeCount() ?? -1)
            lastBadgeCount = initial >= 0 ? initial : nil
        } else {
            diagnosticSummary = "缺少辅助功能权限"
        }

        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled, let self, self.isEnabled else { continue }
                guard AXIsProcessTrusted() else {
                    self.diagnosticSummary = "缺少辅助功能权限"
                    continue
                }
                self.checkNotificationBanner()
                self.checkDockBadgeFallback()
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: - Primary: NotificationCenter AX Banner Extraction

    private func checkNotificationBanner() {
        guard let ncApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
            return
        }
        let appElem = AXUIElementCreateApplication(ncApp.processIdentifier)
        var windowsValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElem, kAXWindowsAttribute as CFString, &windowsValue) == .success,
              let windows = windowsValue as? [AXUIElement], !windows.isEmpty else {
            return
        }

        for window in windows {
            // Only inspect real notification windows; skip any menu bar or desktop overlay
            var roleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXRoleAttribute as CFString, &roleRef)
            if let role = roleRef as? String, role == kAXMenuBarRole || role == kAXMenuRole {
                continue
            }

            var texts: [String] = []
            collectStrings(from: window, depth: 0, into: &texts)
            guard !texts.isEmpty else { continue }

            appendDiagLog("NC window texts=\(texts.prefix(8))")

            // Check whether this banner belongs to the target app
            let matched = texts.contains { text in
                profile.matchKeywords.contains { kw in
                    text.localizedCaseInsensitiveContains(kw)
                }
            }
            guard matched else { continue }

            // Filter out pure app name / generic action button labels
            let ignored = Set(profile.matchKeywords + ["关闭", "回复", "选项", "Close", "Reply", "Options", "Clear"])
            let meaningful = texts.filter { str in
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                return !trimmed.isEmpty && !ignored.contains(trimmed) && trimmed.count <= 240
            }

            let sender = meaningful.first ?? "\(profile.displayName)新消息"
            let body = meaningful.dropFirst().joined(separator: " · ")
            let fingerprint = "\(sender)|\(body)"
            let now = Date()

            // Deduplicate the same on-screen banner while it stays visible (~10s)
            if fingerprint == lastBannerFingerprint && now.timeIntervalSince(lastBannerDate) < 10.0 {
                return
            }

            lastBannerFingerprint = fingerprint
            lastBannerDate = now
            // Sync badge baseline so fallback doesn't double-fire for this message
            let latestBadge = max(readDockBadgeCount() ?? -1, readMenuBarBadgeCount() ?? -1)
            if latestBadge >= 0 {
                lastBadgeCount = latestBadge
            }

            sink?(NoticePayload(
                sourceId: profile.id,
                sourceName: profile.displayName,
                title: sender,
                body: body.isEmpty ? "收到一条新消息" : body,
                level: .flash,
                category: .message,
                accentHex: profile.accentHex,
                bundleId: profile.bundleIds.first,
                conversationKey: "\(profile.id)-\(sender)",
                symbolName: profile.symbolName
            ))
            return
        }
    }

    private func collectStrings(from element: AXUIElement, depth: Int, skipMenus: Bool = true, into results: inout [String]) {
        guard depth < 18, results.count < 32 else { return }

        if skipMenus {
            var roleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
               let role = roleRef as? String,
               role == kAXMenuBarRole || role == kAXMenuRole {
                return
            }
        }

        let attrs: [String] = [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
        for attr in attrs {
            var ref: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, attr as CFString, &ref) == .success,
               let str = ref as? String {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, !results.contains(trimmed) {
                    results.append(trimmed)
                }
            }
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                collectStrings(from: child, depth: depth + 1, skipMenus: skipMenus, into: &results)
            }
        }
    }

    // MARK: - Fallback: Dock Badge (`AXStatusLabel`) + Menu Bar Status Item

    private func checkDockBadgeFallback() {
        let dockBadge = readDockBadgeCount()
        let menuBarBadge = readMenuBarBadgeCount()
        let combined = max(dockBadge ?? -1, menuBarBadge ?? -1)

        guard combined >= 0 else {
            diagnosticSummary = "已授权 · 未读到\(profile.displayName)角标"
            return
        }

        let dStr = dockBadge.map(String.init) ?? "-"
        let mStr = menuBarBadge.map(String.init) ?? "-"
        diagnosticSummary = "已授权 · Dock=\(dStr) 菜单栏=\(mStr)"

        let previous = lastBadgeCount ?? combined
        if combined != previous {
            appendDiagLog("badge changed: prev=\(previous) -> now=\(combined) (dock=\(dStr), menu=\(mStr))")
        }
        lastBadgeCount = combined

        guard combined > previous else { return }
        // Skip fallback if banner watcher just delivered a rich notice within 2.5s
        if Date().timeIntervalSince(lastBannerDate) < 2.5 {
            return
        }

        let delta = combined - previous
        let bodyText = delta > 1
            ? "收到 \(delta) 条新消息（当前共 \(combined) 条未读）"
            : "有 \(combined) 条未读消息，点击前往查看"

        sink?(NoticePayload(
            sourceId: profile.id,
            sourceName: profile.displayName,
            title: "\(profile.displayName)有新消息",
            body: bodyText,
            level: .flash,
            category: .message,
            accentHex: profile.accentHex,
            bundleId: profile.bundleIds.first,
            conversationKey: "\(profile.id)-badge",
            symbolName: profile.symbolName
        ))
    }

    private func readMenuBarBadgeCount() -> Int? {
        for bid in profile.bundleIds {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first else {
                continue
            }
            let appElem = AXUIElementCreateApplication(app.processIdentifier)
            var extrasRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElem, "AXExtrasMenuBar" as CFString, &extrasRef) == .success,
                  let extras = extrasRef else {
                continue
            }
            var texts: [String] = []
            collectStrings(from: extras as! AXUIElement, depth: 0, skipMenus: false, into: &texts)
            for text in texts {
                let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "+", with: "")
                if !cleaned.isEmpty, cleaned.allSatisfy(\.isNumber), let num = Int(cleaned), num < 10_000 {
                    return num
                }
            }
            // Fallback: extract embedded integer if title is like "微信 4" or "4条未读"
            for text in texts {
                let digits = text.filter(\.isNumber)
                if !digits.isEmpty, let num = Int(digits), num < 10_000 {
                    return num
                }
            }
            return 0
        }
        return nil
    }

    private static let diagDateFormatter = ISO8601DateFormatter()

    private func appendDiagLog(_ line: String) {
        guard ProcessInfo.processInfo.environment["MENISCUS_DEBUG_DIAG"] == "1"
            || UserDefaults.standard.bool(forKey: "meniscus.debugDiagLog") else { return }
        let path = "/tmp/meniscus-diag.log"
        let ts = Self.diagDateFormatter.string(from: Date())
        let entry = "[\(ts)] \(line)\n"
        if let data = entry.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: path),
               let attrs = try? FileManager.default.attributesOfItem(atPath: path),
               let size = attrs[.size] as? Int, size < 32_768,
               let handle = FileHandle(forWritingAtPath: path) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
            }
        }
    }

    private func readDockBadgeCount() -> Int? {
        guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return nil
        }
        let dockElem = AXUIElementCreateApplication(dockApp.processIdentifier)
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dockElem, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return nil
        }

        for list in children {
            var itemsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(list, kAXChildrenAttribute as CFString, &itemsRef) == .success,
                  let items = itemsRef as? [AXUIElement] else {
                continue
            }
            for item in items {
                var titleRef: CFTypeRef?
                AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleRef)
                let title = (titleRef as? String) ?? ""

                var urlRef: CFTypeRef?
                AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &urlRef)
                let urlStr = (urlRef as? URL)?.path ?? (urlRef as? String) ?? ""

                let matchesApp = profile.matchKeywords.contains { kw in
                    title.localizedCaseInsensitiveContains(kw) || urlStr.localizedCaseInsensitiveContains(kw)
                }
                guard matchesApp else { continue }

                var labelRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &labelRef) == .success,
                   let label = labelRef as? String {
                    let digits = label.filter(\.isNumber)
                    if let num = Int(digits) {
                        return num
                    }
                    return label.isEmpty ? 0 : 1
                }
                return 0
            }
        }
        return nil
    }
}
