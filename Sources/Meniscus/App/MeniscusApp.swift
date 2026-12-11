import AppKit
import MeniscusCore

@main
@MainActor
final class MeniscusAppDelegate: NSObject, NSApplicationDelegate {
    private let controller = IslandController()
    private lazy var controlPanelStore = ControlPanelStore(controller: controller)
    private var notchWindowController: NotchWindowController?
    private var controlPanelWindowController: ControlPanelWindowController?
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
        setupMainMenu()
        setupControlPanel()

        let notchWC = NotchWindowController(controller: controller)
        self.notchWindowController = notchWC
        notchWC.show()

        startSources()
        syncStatusBarVisibility()
        refreshControlPanelSnapshot()

        // Gentle welcome ripple on launch so the user immediately sees the meniscus alive;
        // auto-mark it read after its banner dismisses so idle music mode surfaces immediately.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard let self else { return }
            self.controller.receive(NoticePayload(
                sourceId: "meniscus",
                sourceName: "Meniscus",
                title: "Meniscus 已就绪",
                body: "悬停或点击顶边展开 · 点击 ⚙ 或按 ⌘, 打开控制面板",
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
        controlPanelWindowController?.tearDown()
        notchWindowController?.tearDown()
        socketBridge?.stop()
        nowPlaying.stop()
        for source in watchedSources {
            source.stop()
        }
    }

    // MARK: - Main Menu (Standard macOS Shortcuts: ⌘, / ⌘W / ⌘Q)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Meniscus")
        let settingsItem = NSMenuItem(title: "控制面板…", action: #selector(openControlPanel), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        let hideItem = NSMenuItem(title: "隐藏 Meniscus", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(hideItem)
        let quitItem = NSMenuItem(title: "退出 Meniscus", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (so standard copy / select-all work cleanly inside windows)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Control Panel

    private func setupControlPanel() {
        let store = controlPanelStore
        store.onShowMenuBarIconChanged = { [weak self] _ in
            self?.syncStatusBarVisibility()
        }
        store.onSetWatchedSourceEnabled = { [weak self] id, enabled in
            self?.setWatchedSource(id: id, enabled: enabled)
        }
        store.onSetNowPlayingEnabled = { [weak self] enabled in
            self?.setNowPlaying(enabled: enabled)
        }
        store.onInstallCodexHooks = { [weak self] in
            self?.installCodexHooks()
        }
        store.onUninstallCodexHooks = { [weak self] in
            self?.uninstallCodexHooks()
        }
        store.onInstallAgyHooks = { [weak self] in
            self?.installAgyHooks()
        }
        store.onUninstallAgyHooks = { [weak self] in
            self?.uninstallAgyHooks()
        }
        store.onRequestAccessibility = { [weak self] in
            self?.requestAccessibility()
        }
        store.onRefreshSnapshot = { [weak self] in
            self?.refreshControlPanelSnapshot()
        }
        store.onQuitApp = { [weak self] in
            self?.quitApp()
        }

        controlPanelWindowController = ControlPanelWindowController(store: store)
        controller.onOpenSettings = { [weak self] in
            self?.showControlPanel(tab: nil)
        }
    }

    private func showControlPanel(tab: ControlPanelTab? = nil) {
        refreshControlPanelSnapshot()
        controlPanelWindowController?.show(tab: tab)
    }

    private func refreshControlPanelSnapshot() {
        let store = controlPanelStore
        if let t3 = watchedSources.first(where: { $0.id == "t3" }) {
            store.t3Enabled = t3.isEnabled
            store.t3Summary = t3.diagnosticSummary
        }
        if let wechat = watchedSources.first(where: { $0.id == "wechat" }) {
            store.wechatEnabled = wechat.isEnabled
            store.wechatSummary = wechat.diagnosticSummary
        }
        store.nowPlayingEnabled = nowPlaying.isEnabled
        store.nowPlayingSummary = nowPlaying.diagnosticSummary
        store.mediaControlInstalled = NowPlayingService.resolveBinaryPath() != nil
        store.codexStatus = codexHooks.checkStatus()
        store.agyStatus = agyHooks.checkStatus()
        store.accessibilityTrusted = MacAppNoticeSource.isAccessibilityTrusted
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
            self?.controlPanelStore.nowPlayingSummary = self?.nowPlaying.diagnosticSummary ?? ""
        }

        for source in watchedSources {
            source.start { [weak self] payload in
                self?.controller.receive(payload)
            }
        }
    }

    // MARK: - Slim Hideable Menu Bar

    private func syncStatusBarVisibility() {
        if controlPanelStore.showMenuBarIcon {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                button.image = NSImage(systemSymbolName: "drop.halffull", accessibilityDescription: "Meniscus")
                button.image?.isTemplate = true
            }
            statusMenu.delegate = self
            item.menu = statusMenu
            self.statusItem = item
            populateMenu(statusMenu)
        } else if let existing = statusItem {
            NSStatusBar.system.removeStatusItem(existing)
            self.statusItem = nil
        }
    }

    private func rebuildMenu() {
        guard statusItem != nil else { return }
        populateMenu(statusMenu)
    }

    private func populateMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggleItem = NSMenuItem(title: "展开 / 收起灵动岛", action: #selector(toggleIsland), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        addThemeMenu(to: menu)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "控制面板…", action: #selector(openControlPanel), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "退出 Meniscus", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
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

    // MARK: - Actions

    @objc private func toggleIsland() {
        controller.toggleExpanded()
    }

    @objc private func openControlPanel() {
        showControlPanel(tab: nil)
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        controller.themeId = IslandThemeCatalog.resolveID(raw, available: ThemeRegistry.all.map(\.id))
        rebuildMenu()
    }

    private func setWatchedSource(id: String, enabled: Bool) {
        guard let source = watchedSources.first(where: { $0.id == id }) else { return }
        source.isEnabled = enabled
        refreshControlPanelSnapshot()
    }

    private func setNowPlaying(enabled: Bool) {
        nowPlaying.isEnabled = enabled
        refreshControlPanelSnapshot()
    }

    private func installCodexHooks() {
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
        refreshControlPanelSnapshot()
    }

    private func uninstallCodexHooks() {
        try? codexHooks.uninstall()
        controller.receive(NoticePayload(
            sourceId: "codex",
            sourceName: "Codex",
            title: "Codex 钩子已移除",
            body: "原 hooks.json 中的其他配置保持不变",
            level: .plain,
            category: .info
        ))
        refreshControlPanelSnapshot()
    }

    private func installAgyHooks() {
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
        refreshControlPanelSnapshot()
    }

    private func uninstallAgyHooks() {
        try? agyHooks.uninstall()
        controller.receive(NoticePayload(
            sourceId: "agy",
            sourceName: "Antigravity",
            title: "Antigravity 钩子已移除",
            body: "原 ~/.gemini/config/hooks.json 中的其他配置保持不变",
            level: .plain,
            category: .info
        ))
        refreshControlPanelSnapshot()
    }

    private func handleControlCommand(_ cmd: SocketControlCommand) {
        switch cmd.action.lowercased() {
        case "expand":
            controller.openExpanded()
        case "collapse":
            controller.collapseToIdle()
        case "toggle":
            controller.toggleExpanded()
        case "settings", "panel":
            let tab = cmd.value.flatMap { ControlPanelTab(rawValue: $0.lowercased()) }
            showControlPanel(tab: tab)
        case "close-settings":
            controlPanelWindowController?.close()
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

    private func requestAccessibility() {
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
