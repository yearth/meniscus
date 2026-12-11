import AppKit
import MeniscusCore

@main
@MainActor
final class MeniscusAppDelegate: NSObject, NSApplicationDelegate {
    private let controller = IslandController()
    private var notchWindowController: NotchWindowController?
    private var statusItem: NSStatusItem?
    private let statusMenu = NSMenu()
    private var socketBridge: SocketBridge?
    private let codexHooks = CodexHookManager()
    private let agyHooks = AntigravityHookManager()
    private let nowPlaying = NowPlayingService()
    private let watchedSources: [any NoticeSource] = [T3CodeSource(), MacAppNoticeSource(profile: .wechat)]

    static func main() {
        let app = NSApplication.shared
        let delegate = MeniscusAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let notchWC = NotchWindowController(controller: controller)
        self.notchWindowController = notchWC
        notchWC.show()

        startSources()
        setupStatusBar()

        // Gentle welcome ripple on launch so the user immediately sees the meniscus alive;
        // auto-mark it read after its banner dismisses so idle music mode surfaces immediately.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard let self else { return }
            self.controller.receive(NoticePayload(
                sourceId: "meniscus",
                sourceName: "Meniscus",
                title: "Meniscus 已就绪",
                body: "悬停或点击顶边展开 · 菜单栏可配置 Agent、微信与音乐监听",
                level: .flash,
                category: .info,
                accentHex: "#60A5FA",
                conversationKey: "meniscus-welcome"
            ))
            try? await Task.sleep(for: .milliseconds(4200))
            if let welcome = self.controller.notices.first(where: { $0.conversationKey == "meniscus-welcome" && $0.unread }) {
                self.controller.markRead(id: welcome.id)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        notchWindowController?.tearDown()
        socketBridge?.stop()
        nowPlaying.stop()
        for source in watchedSources {
            source.stop()
        }
    }

    // MARK: - Sources

    private func startSources() {
        let bridge = SocketBridge(
            onPayload: { [weak self] payload in
                Task { @MainActor in
                    self?.controller.receive(payload)
                }
            },
            onControl: { [weak self] cmd in
                Task { @MainActor in
                    self?.handleControlCommand(cmd)
                }
            }
        )
        bridge.start()
        self.socketBridge = bridge

        controller.onTogglePlayPause = { [weak self] in self?.nowPlaying.togglePlayPause() }
        controller.onNextTrack = { [weak self] in self?.nowPlaying.nextTrack() }
        controller.onPreviousTrack = { [weak self] in self?.nowPlaying.previousTrack() }
        controller.onSeekMedia = { [weak self] seconds in self?.nowPlaying.seek(to: seconds) }
        nowPlaying.start { [weak self] state, artwork in
            self?.controller.updateMedia(state: state, artwork: artwork)
        }

        for source in watchedSources {
            source.start { [weak self] payload in
                self?.controller.receive(payload)
            }
        }
    }

    // MARK: - Menu Bar

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "drop.halffull", accessibilityDescription: "Meniscus")
            button.image?.isTemplate = true
        }
        statusMenu.delegate = self
        item.menu = statusMenu
        self.statusItem = item
        populateMenu(statusMenu)
    }

    private func rebuildMenu() {
        populateMenu(statusMenu)
    }

    private func populateMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        addIslandToggle(to: menu)
        menu.addItem(.separator())
        addDemoMenu(to: menu)
        addThemeMenu(to: menu)
        addIdleAppearanceMenu(to: menu)
        addPixelMascotMenu(to: menu)
        addDisplayOptions(to: menu)
        menu.addItem(.separator())
        addCodexHookItem(to: menu)
        addAntigravityHookItem(to: menu)
        addNowPlayingItem(to: menu)
        addWatchedSourceItems(to: menu)
        addAccessibilityItem(to: menu)
        menu.addItem(.separator())
        addQuitItem(to: menu)
    }

    private func addIslandToggle(to menu: NSMenu) {
        let toggleItem = NSMenuItem(title: "展开 / 收起灵动岛", action: #selector(toggleIsland), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
    }

    private func addDemoMenu(to menu: NSMenu) {
        let demoMenu = NSMenu()
        addDemoItem(to: demoMenu, title: "T3 Code 任务完成（黑曜银光）", kind: "t3-done")
        addDemoItem(to: demoMenu, title: "Antigravity 任务完成（星云靛蓝）", kind: "agy-done")
        addDemoItem(to: demoMenu, title: "Codex 任务完成（冰蓝液态）", kind: "codex-done")
        addDemoItem(to: demoMenu, title: "Codex 等待审批（琥珀常驻）", kind: "codex-approval")
        addDemoItem(to: demoMenu, title: "微信新消息（翠绿波纹）", kind: "wechat")
        addDemoItem(to: demoMenu, title: "弯液面微光测试", kind: "default")
        let demoRoot = NSMenuItem(title: "发送测试通知", action: nil, keyEquivalent: "")
        demoRoot.submenu = demoMenu
        menu.addItem(demoRoot)
    }

    private func addThemeMenu(to menu: NSMenu) {
        let themeMenu = NSMenu()
        for theme in ThemeRegistry.all {
            let entry = NSMenuItem(title: "\(theme.displayName)（\(theme.shortDescription)）", action: #selector(selectTheme(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = theme.id.rawValue
            entry.state = controller.themeId == theme.id ? .on : .off
            themeMenu.addItem(entry)
        }
        let themeRoot = NSMenuItem(title: "外观主题：\(controller.theme.displayName)", action: nil, keyEquivalent: "")
        themeRoot.submenu = themeMenu
        menu.addItem(themeRoot)
    }

    private func addIdleAppearanceMenu(to menu: NSMenu) {
        let idleMenu = NSMenu()
        for style in IdleAppearance.allCases {
            let entry = NSMenuItem(title: style.displayName, action: #selector(selectIdleAppearance(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = style.rawValue
            entry.state = controller.idleAppearance == style ? .on : .off
            idleMenu.addItem(entry)
        }
        let idleRoot = NSMenuItem(title: "闲置形态（外接屏）", action: nil, keyEquivalent: "")
        idleRoot.submenu = idleMenu
        menu.addItem(idleRoot)
    }

    private func addPixelMascotMenu(to menu: NSMenu) {
        let mascotMenu = NSMenu()
        for style in PixelMascotStyle.allCases {
            let entry = NSMenuItem(title: style.displayName, action: #selector(selectPixelMascot(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = style.rawValue
            entry.state = controller.pixelMascot == style ? .on : .off
            mascotMenu.addItem(entry)
        }
        let mascotRoot = NSMenuItem(title: "收起态像素动画", action: nil, keyEquivalent: "")
        mascotRoot.submenu = mascotMenu
        menu.addItem(mascotRoot)
    }

    private func addDisplayOptions(to menu: NSMenu) {
        let animItem = NSMenuItem(title: "启用液态与弹簧动效", action: #selector(toggleAnimations), keyEquivalent: "")
        animItem.target = self
        animItem.state = controller.animationsEnabled ? .on : .off
        menu.addItem(animItem)

        let fullScreenItem = NSMenuItem(title: "全屏时自动隐藏（新消息短暂弹出）", action: #selector(toggleFullScreenHide), keyEquivalent: "")
        fullScreenItem.target = self
        fullScreenItem.state = controller.hideInFullScreen ? .on : .off
        menu.addItem(fullScreenItem)
    }

    private func addCodexHookItem(to menu: NSMenu) {
        let codexStatus = codexHooks.checkStatus()
        let codexTitle: String
        let codexAction: Selector?
        switch codexStatus {
        case .notDetected:
            codexTitle = "Codex：未检测到 ~/.codex"
            codexAction = nil
        case .notInstalled:
            codexTitle = "Codex：安装 ~/.codex/hooks.json 钩子"
            codexAction = #selector(installCodexHooks)
        case .installed:
            codexTitle = "Codex：已安装钩子（点击卸载）"
            codexAction = #selector(uninstallCodexHooks)
        case .invalidJSON:
            codexTitle = "Codex：hooks.json 格式异常（请手动检查）"
            codexAction = nil
        }
        let codexItem = NSMenuItem(title: codexTitle, action: codexAction, keyEquivalent: "")
        codexItem.target = self
        if codexStatus == .installed { codexItem.state = .on }
        menu.addItem(codexItem)
    }

    private func addAntigravityHookItem(to menu: NSMenu) {
        let agyStatus = agyHooks.checkStatus()
        let agyTitle: String
        let agyAction: Selector?
        switch agyStatus {
        case .notDetected:
            agyTitle = "Antigravity (agy)：未检测到 ~/.gemini"
            agyAction = nil
        case .notInstalled:
            agyTitle = "Antigravity (agy)：安装 ~/.gemini/config/hooks.json 钩子"
            agyAction = #selector(installAgyHooks)
        case .installed:
            agyTitle = "Antigravity (agy)：已安装钩子（点击卸载）"
            agyAction = #selector(uninstallAgyHooks)
        case .invalidJSON:
            agyTitle = "Antigravity (agy)：hooks.json 格式异常（请手动检查）"
            agyAction = nil
        }
        let agyItem = NSMenuItem(title: agyTitle, action: agyAction, keyEquivalent: "")
        agyItem.target = self
        if agyStatus == .installed { agyItem.state = .on }
        menu.addItem(agyItem)
    }

    private func addWatchedSourceItems(to menu: NSMenu) {
        for source in watchedSources {
            let item = NSMenuItem(title: "\(source.menuTitlePrefix)（\(source.diagnosticSummary)）", action: #selector(toggleWatchedSource(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = source.id
            item.state = source.isEnabled ? .on : .off
            menu.addItem(item)
        }
    }

    private func addNowPlayingItem(to menu: NSMenu) {
        let item = NSMenuItem(title: "音乐与歌词监听（\(nowPlaying.diagnosticSummary)）", action: #selector(toggleNowPlaying), keyEquivalent: "")
        item.target = self
        item.state = nowPlaying.isEnabled ? .on : .off
        menu.addItem(item)
    }

    private func addAccessibilityItem(to menu: NSMenu) {
        let axTrusted = MacAppNoticeSource.isAccessibilityTrusted
        let axTitle = axTrusted ? "辅助功能权限：已授权" : "辅助功能权限：未授权（点击前往开启）"
        let axItem = NSMenuItem(title: axTitle, action: axTrusted ? nil : #selector(requestAccessibility), keyEquivalent: "")
        axItem.target = self
        if axTrusted { axItem.state = .on }
        menu.addItem(axItem)
    }

    private func addQuitItem(to menu: NSMenu) {
        let quitItem = NSMenuItem(title: "退出 Meniscus", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func addDemoItem(to menu: NSMenu, title: String, kind: String) {
        let item = NSMenuItem(title: title, action: #selector(triggerDemo(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = kind
        menu.addItem(item)
    }

    @objc private func toggleIsland() {
        controller.toggleExpanded()
    }

    @objc private func triggerDemo(_ sender: NSMenuItem) {
        guard let kind = sender.representedObject as? String else { return }
        controller.sendDemoNotice(kind: kind)
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        controller.themeId = IslandThemeCatalog.resolveID(raw, available: ThemeRegistry.all.map(\.id))
        rebuildMenu()
    }

    @objc private func selectIdleAppearance(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = IdleAppearance(rawValue: raw) else { return }
        controller.idleAppearance = style
        rebuildMenu()
    }

    @objc private func selectPixelMascot(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = PixelMascotStyle(rawValue: raw) else { return }
        controller.pixelMascot = style
        rebuildMenu()
    }

    @objc private func toggleAnimations() {
        controller.animationsEnabled.toggle()
        rebuildMenu()
    }

    @objc private func toggleFullScreenHide() {
        controller.hideInFullScreen.toggle()
        rebuildMenu()
    }

    @objc private func installCodexHooks() {
        do {
            try codexHooks.install()
            controller.receive(NoticePayload(
                sourceId: "codex",
                sourceName: "Codex",
                title: "Codex 钩子已安装",
                body: "请在 Codex 中输入 /hooks 或在设置中信任 Meniscus 钩子",
                level: .flash,
                category: .success,
                accentHex: "#34D399"
            ))
        } catch {
            controller.receive(NoticePayload(
                sourceId: "codex",
                sourceName: "Codex",
                title: "Codex 钩子安装失败",
                body: error.localizedDescription,
                level: .flash,
                category: .error,
                accentHex: "#F87171"
            ))
        }
        rebuildMenu()
    }

    @objc private func uninstallCodexHooks() {
        try? codexHooks.uninstall()
        controller.receive(NoticePayload(
            sourceId: "codex",
            sourceName: "Codex",
            title: "Codex 钩子已移除",
            body: "原 hooks.json 中的其他配置保持不变",
            level: .plain,
            category: .info
        ))
        rebuildMenu()
    }

    @objc private func installAgyHooks() {
        do {
            try agyHooks.install()
            controller.receive(NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 钩子已安装",
                body: "已写入 ~/.gemini/config/hooks.json，agy CLI 完成后将自动提醒",
                level: .flash,
                category: .success,
                accentHex: "#818CF8",
                symbolName: "arrow.up.circle.fill"
            ))
        } catch {
            controller.receive(NoticePayload(
                sourceId: "agy",
                sourceName: "Antigravity",
                title: "Antigravity 钩子安装失败",
                body: error.localizedDescription,
                level: .flash,
                category: .error,
                accentHex: "#F87171"
            ))
        }
        rebuildMenu()
    }

    @objc private func uninstallAgyHooks() {
        try? agyHooks.uninstall()
        controller.receive(NoticePayload(
            sourceId: "agy",
            sourceName: "Antigravity",
            title: "Antigravity 钩子已移除",
            body: "原 ~/.gemini/config/hooks.json 中的其他配置保持不变",
            level: .plain,
            category: .info
        ))
        rebuildMenu()
    }

    @objc private func toggleWatchedSource(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let source = watchedSources.first(where: { $0.id == id }) else { return }
        source.isEnabled.toggle()
        rebuildMenu()
    }

    @objc private func toggleNowPlaying() {
        nowPlaying.isEnabled.toggle()
        rebuildMenu()
    }

    private func handleControlCommand(_ cmd: SocketControlCommand) {
        switch cmd.action.lowercased() {
        case "expand":
            controller.openExpanded()
        case "collapse":
            controller.collapseToIdle()
        case "toggle":
            controller.toggleExpanded()
        case "theme":
            if let raw = cmd.value, !raw.isEmpty {
                controller.themeId = IslandThemeCatalog.resolveID(raw, available: ThemeRegistry.all.map(\.id))
            } else {
                controller.cycleTheme()
            }
            rebuildMenu()
        case "focus":
            if cmd.value?.lowercased() == "music", controller.hasActiveMedia {
                controller.expandedFocus = .music
            } else {
                controller.expandedFocus = .notices
            }
        case "mark-all-read", "read-all":
            controller.markAllRead()
        case "clear":
            controller.clearNotices()
        default:
            break
        }
    }

    @objc private func requestAccessibility() {
        MacAppNoticeSource.promptAccessibilityPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

extension MeniscusAppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        populateMenu(menu)
    }
}
