import MeniscusCore
import SwiftUI

/// Codenotch-inspired lightweight macOS Control Panel for Meniscus:
/// dark native sidebar (Sources / Appearance / General + pinned Quit & version)
/// paired with clean grouped cards on the right canvas.
struct ControlPanelView: View {
    @Bindable var store: ControlPanelStore
    @State private var hoveredTab: ControlPanelTab? = nil
    @State private var hoveredQuit = false
    @State private var showDebugDemos = false

    private let sidebarBackground = Color(red: 0.082, green: 0.084, blue: 0.094)
    private let canvasBackground = Color(red: 0.052, green: 0.053, blue: 0.062)
    private let cardBackground = Color(red: 0.095, green: 0.097, blue: 0.110)
    private let cardBorder = Color.white.opacity(0.075)
    private let hairline = Color.white.opacity(0.065)
    private let primaryText = Color(red: 0.95, green: 0.955, blue: 0.97)
    private let secondaryText = Color.white.opacity(0.62)
    private let mutedText = Color.white.opacity(0.42)
    private let accentBlue = Color(red: 0.24, green: 0.56, blue: 0.98)

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 184)
                .background(sidebarBackground)

            Rectangle()
                .fill(hairline)
                .frame(width: 1)

            detailCanvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(canvasBackground)
        }
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(.dark)
    }

    // MARK: - Left Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand header below macOS traffic lights
            HStack(spacing: 9) {
                SourceIconView(
                    sourceId: "meniscus",
                    symbolName: "drop.fill",
                    accentHex: "#60A5FA",
                    size: 22,
                    theme: .obsidianLiquid
                )
                Text("Meniscus")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(primaryText)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 42)
            .padding(.bottom, 16)

            // Primary navigation
            VStack(spacing: 3) {
                ForEach(ControlPanelTab.allCases) { tab in
                    sidebarNavButton(tab)
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 16)

            // Bottom pinned Quit + Version
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    store.onQuitApp?()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "power")
                            .font(.system(size: 12, weight: .medium))
                        Text("退出 Meniscus")
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                    }
                    .foregroundStyle(hoveredQuit ? Color(red: 0.98, green: 0.52, blue: 0.52) : secondaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        hoveredQuit ? Color.white.opacity(0.06) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hoveredQuit = $0 }

                Text("Meniscus \(store.appVersion)")
                    .font(.system(size: 11))
                    .foregroundStyle(mutedText)
                    .padding(.horizontal, 10)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 16)
        }
    }

    private func sidebarNavButton(_ tab: ControlPanelTab) -> some View {
        let isSelected = store.selectedTab == tab
        let isHovered = hoveredTab == tab

        return Button {
            store.selectedTab = tab
            store.refresh()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(isSelected ? primaryText : secondaryText)
                    .frame(width: 16)
                Text(tab.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? primaryText : secondaryText)
                Spacer()
                if tab == .sources {
                    Text("\(store.connectedSourceCount)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(isSelected ? primaryText.opacity(0.85) : mutedText)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.11))
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
        }
    }

    // MARK: - Right Detail Canvas

    private var detailCanvas: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Page header
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.selectedTab.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(primaryText)
                    Text(store.selectedTab.subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(secondaryText)
                }
                .padding(.top, 8)

                switch store.selectedTab {
                case .sources:
                    sourcesContent
                case .appearance:
                    appearanceContent
                case .general:
                    generalContent
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
    }

    // MARK: - Tab 1: Sources (接入源)

    private enum SourceKind: String, Identifiable {
        case t3
        case codex
        case agy
        case wechat
        case nowPlaying

        var id: String { rawValue }
    }

    private func isSourceConnected(_ kind: SourceKind) -> Bool {
        switch kind {
        case .t3: return store.t3Enabled
        case .codex: return store.codexStatus == .installed
        case .agy: return store.agyStatus == .installed
        case .wechat: return store.wechatEnabled
        case .nowPlaying: return store.nowPlayingEnabled && store.mediaControlInstalled
        }
    }

    private var allSourceKinds: [SourceKind] {
        [.t3, .codex, .agy, .wechat, .nowPlaying]
    }

    @ViewBuilder
    private var sourcesContent: some View {
        let connected = allSourceKinds.filter { isSourceConnected($0) }
        let disconnected = allSourceKinds.filter { !isSourceConnected($0) }

        if !connected.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                sectionHeader("已连接")
                VStack(spacing: 8) {
                    ForEach(connected) { kind in
                        sourceCard(kind)
                    }
                }
            }
        }

        if !disconnected.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                sectionHeader("未连接")
                VStack(spacing: 8) {
                    ForEach(disconnected) { kind in
                        sourceCard(kind)
                    }
                }
            }
        }

        Text("本地钩子写入前会自动备份原始 hooks.json，且仅增删 Meniscus 条目，不覆盖你的其他配置。")
            .font(.system(size: 11))
            .foregroundStyle(mutedText)
            .padding(.top, 2)
    }

    @ViewBuilder
    private func sourceCard(_ kind: SourceKind) -> some View {
        switch kind {
        case .t3:
            sourceRowCard(
                icon: AnyView(SourceIconView(sourceId: "t3", symbolName: "terminal.fill", accentHex: "#D4D4D8", size: 28, theme: .obsidianLiquid)),
                title: "T3 Code",
                subtitle: "\(store.t3Summary) · 监听本地会话完成事件",
                trailing: AnyView(
                    Toggle("", isOn: Binding(
                        get: { store.t3Enabled },
                        set: { store.onSetWatchedSourceEnabled?("t3", $0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accentBlue)
                )
            )

        case .codex:
            sourceRowCard(
                icon: AnyView(SourceIconView(sourceId: "codex", symbolName: "terminal.fill", accentHex: "#60A5FA", size: 28, theme: .obsidianLiquid)),
                title: "Codex",
                subtitle: codexSubtitle,
                trailing: AnyView(codexActionControl)
            )

        case .agy:
            sourceRowCard(
                icon: AnyView(SourceIconView(sourceId: "agy", symbolName: "arrow.up.circle.fill", accentHex: "#818CF8", size: 28, theme: .obsidianLiquid)),
                title: "Antigravity (agy)",
                subtitle: agySubtitle,
                trailing: AnyView(agyActionControl)
            )

        case .wechat:
            sourceRowCard(
                icon: AnyView(SourceIconView(sourceId: "wechat", symbolName: "message.fill", accentHex: "#22C55E", size: 28, theme: .obsidianLiquid)),
                title: "微信",
                subtitle: wechatSubtitle,
                trailing: AnyView(
                    HStack(spacing: 10) {
                        if store.wechatEnabled && !store.accessibilityTrusted {
                            compactPillButton("去授权", prominent: false) {
                                store.onRequestAccessibility?()
                            }
                        }
                        Toggle("", isOn: Binding(
                            get: { store.wechatEnabled },
                            set: { store.onSetWatchedSourceEnabled?("wechat", $0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(accentBlue)
                    }
                )
            )

        case .nowPlaying:
            sourceRowCard(
                icon: AnyView(
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#1E293B"), Color(hex: "#0F172A")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Image(systemName: "music.note")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hex: "#60A5FA"))
                    }
                    .frame(width: 28, height: 28)
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7)
                    }
                ),
                title: "音乐与歌词",
                subtitle: store.mediaControlInstalled
                    ? "\(store.nowPlayingSummary) · 顶栏实时歌词与迷你播放控制"
                    : "未安装 media-control（执行 brew install media-control）",
                trailing: AnyView(
                    Toggle("", isOn: Binding(
                        get: { store.nowPlayingEnabled },
                        set: { store.onSetNowPlayingEnabled?($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(accentBlue)
                    .disabled(!store.mediaControlInstalled)
                )
            )
        }
    }

    private var codexSubtitle: String {
        switch store.codexStatus {
        case .installed: return "已安装钩子 · ~/.codex/hooks.json"
        case .notInstalled: return "检测到 ~/.codex · 可一键写入完成与审批提醒钩子"
        case .notDetected: return "未检测到 ~/.codex 目录"
        case .invalidJSON: return "~/.codex/hooks.json 格式异常，请先手动修复"
        }
    }

    @ViewBuilder
    private var codexActionControl: some View {
        switch store.codexStatus {
        case .installed:
            HStack(spacing: 8) {
                statusDotPill("已启用", color: Color(hex: "#34D399"))
                compactPillButton("卸载", prominent: false) {
                    store.onUninstallCodexHooks?()
                }
            }
        case .notInstalled:
            compactPillButton("安装钩子", prominent: true) {
                store.onInstallCodexHooks?()
            }
        case .notDetected:
            statusDotPill("未检测到", color: mutedText)
        case .invalidJSON:
            statusDotPill("配置异常", color: Color(hex: "#F59E0B"))
        }
    }

    private var agySubtitle: String {
        switch store.agyStatus {
        case .installed: return "已安装钩子 · ~/.gemini/config/hooks.json"
        case .notInstalled: return "检测到 ~/.gemini · 可一键写入 agy 完成与提问钩子"
        case .notDetected: return "未检测到 ~/.gemini 目录"
        case .invalidJSON: return "~/.gemini/config/hooks.json 格式异常，请先手动修复"
        }
    }

    @ViewBuilder
    private var agyActionControl: some View {
        switch store.agyStatus {
        case .installed:
            HStack(spacing: 8) {
                statusDotPill("已启用", color: Color(hex: "#34D399"))
                compactPillButton("卸载", prominent: false) {
                    store.onUninstallAgyHooks?()
                }
            }
        case .notInstalled:
            compactPillButton("安装钩子", prominent: true) {
                store.onInstallAgyHooks?()
            }
        case .notDetected:
            statusDotPill("未检测到", color: mutedText)
        case .invalidJSON:
            statusDotPill("配置异常", color: Color(hex: "#F59E0B"))
        }
    }

    private var wechatSubtitle: String {
        guard store.wechatEnabled else {
            return "已关闭 · 开启后通过系统辅助功能与角标识别新消息"
        }
        if !store.accessibilityTrusted {
            return "等待辅助功能权限 · 授权后即可检测微信消息与角标"
        }
        return "监听中 · 已授权辅助功能，自动检测微信通知与角标"
    }

    private func sourceRowCard(
        icon: AnyView,
        title: String,
        subtitle: String,
        trailing: AnyView
    ) -> some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(primaryText)
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(secondaryText)
                    .lineLimit(2)
            }
            Spacer(minLength: 10)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: 0.85)
        }
    }

    // MARK: - Tab 2: Appearance (外观)

    @ViewBuilder
    private var appearanceContent: some View {
        // Theme gallery cards
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader("主题风格")
            HStack(spacing: 10) {
                ForEach(ThemeRegistry.all) { theme in
                    themePreviewCard(theme)
                }
            }
        }

        // Island behavior & motion
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader("灵动岛形态与动效")
            VStack(spacing: 0) {
                // Idle appearance on external displays
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("外接屏闲置形态")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(primaryText)
                        Text("无物理刘海显示器上，无通知时的静息表现")
                            .font(.system(size: 11))
                            .foregroundStyle(mutedText)
                    }
                    Spacer()
                    Picker("", selection: Bindable(store.controller).idleAppearance) {
                        Text("刘海").tag(IdleAppearance.notch)
                        Text("指示条").tag(IdleAppearance.indicator)
                        Text("隐藏").tag(IdleAppearance.hidden)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 176)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                Divider().overlay(hairline)

                // Pixel mascot
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        if store.controller.pixelMascot != .none {
                            PixelSpriteView(
                                style: store.controller.pixelMascot,
                                accentColor: Color(hex: "#60A5FA"),
                                hasUnread: false,
                                followAccentColor: true,
                                animate: store.controller.animationsEnabled
                            )
                            .frame(width: 22, height: 14)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("收起态像素动画")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(primaryText)
                            Text("黑曜液态主题下刘海左侧的小伴侣")
                                .font(.system(size: 11))
                                .foregroundStyle(mutedText)
                        }
                    }
                    Spacer()
                    Picker("", selection: Bindable(store.controller).pixelMascot) {
                        Text("波纹").tag(PixelMascotStyle.ripple)
                        Text("水母").tag(PixelMascotStyle.jellyfish)
                        Text("小爪").tag(PixelMascotStyle.clawd)
                        Text("关闭").tag(PixelMascotStyle.none)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 196)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                Divider().overlay(hairline)

                // Animations toggle
                settingsToggleRow(
                    title: "液态与弹簧动效",
                    subtitle: "启用展开回弹与新消息液态波纹动画",
                    isOn: Bindable(store.controller).animationsEnabled
                )

                Divider().overlay(hairline)

                // Full screen hide toggle
                settingsToggleRow(
                    title: "全屏应用时自动隐藏",
                    subtitle: "观影或全屏工作时收起刘海，新消息到达时仍会短暂弹出",
                    isOn: Bindable(store.controller).hideInFullScreen
                )
            }
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.85)
            }
        }

        // System Menu Bar visibility
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader("系统菜单栏")
            VStack(spacing: 0) {
                settingsToggleRow(
                    title: "在顶部菜单栏显示水滴图标",
                    subtitle: "关闭后程序继续后台运行，可随时通过灵动岛 ⚙ 按钮或 ⌘, 打开控制面板",
                    isOn: $store.showMenuBarIcon
                )
            }
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.85)
            }
        }
    }

    private func themePreviewCard(_ theme: IslandTheme) -> some View {
        let isSelected = store.controller.themeId == theme.id

        return Button {
            store.controller.themeId = theme.id
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                // Mini stylized notch preview swatch
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            theme.surface.isLightSurface
                                ? Color(red: 0.84, green: 0.84, blue: 0.82)
                                : Color(red: 0.14, green: 0.15, blue: 0.18)
                        )
                        .frame(height: 54)

                    // Mini notch shell inside preview
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [theme.surface.bodyTopColor, theme.surface.bodyBottomColor],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay {
                                if theme.surface.enableBacklightBloom {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color(hex: "#60A5FA").opacity(0.65), lineWidth: 1)
                                } else {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(theme.surface.rimColor, lineWidth: 0.85)
                                }
                            }
                            .shadow(
                                color: theme.surface.enableBacklightBloom ? Color(hex: "#60A5FA").opacity(0.35) : .clear,
                                radius: 5,
                                y: 1
                            )

                        HStack(spacing: 5) {
                            Circle()
                                .fill(theme.surface.isLightSurface ? Color(red: 0.12, green: 0.12, blue: 0.14) : Color(hex: "#60A5FA"))
                                .frame(width: 5, height: 5)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(theme.stage.primaryText.opacity(0.75))
                                .frame(width: 34, height: 3.5)
                            Spacer(minLength: 4)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(theme.stage.mutedText.opacity(0.55))
                                .frame(width: 12, height: 3.5)
                        }
                        .padding(.horizontal, 8)
                    }
                    .frame(width: 96, height: 22)
                    .padding(.top, 9)
                }

                HStack(spacing: 4) {
                    Text(theme.displayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(primaryText)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(accentBlue)
                    }
                }

                Text(themeCompactTagline(theme))
                    .font(.system(size: 10.5))
                    .foregroundStyle(mutedText)
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(isSelected ? accentBlue.opacity(0.85) : cardBorder, lineWidth: isSelected ? 1.4 : 0.85)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func themeCompactTagline(_ theme: IslandTheme) -> String {
        switch theme.id {
        case .obsidianLiquid: return "黑曜玻璃 · 液态波纹"
        case .swissFlat: return "哑光深炭 · 1px 细线"
        case .paperMinimal: return "温润纸感 · 墨色纯平"
        default: return theme.shortDescription
        }
    }

    private func settingsToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(primaryText)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(mutedText)
            }
            Spacer(minLength: 12)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(accentBlue)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    // MARK: - Tab 3: General (通用)

    @ViewBuilder
    private var generalContent: some View {
        // Accessibility permission card
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader("系统权限")
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("辅助功能权限")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(primaryText)
                        statusDotPill(
                            store.accessibilityTrusted ? "已授权" : "未授权",
                            color: store.accessibilityTrusted ? Color(hex: "#34D399") : Color(hex: "#F59E0B")
                        )
                    }
                    Text(
                        store.accessibilityTrusted
                            ? "已具备读取微信通知横幅与 Dock 未读角标所需权限"
                            : "微信消息监听需要辅助功能权限，授权后无需重启即可生效"
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(secondaryText)
                }
                Spacer(minLength: 8)
                Button {
                    store.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(secondaryText)
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("刷新权限状态")

                compactPillButton(store.accessibilityTrusted ? "系统设置" : "前往授权", prominent: !store.accessibilityTrusted) {
                    store.onRequestAccessibility?()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.85)
            }
        }

        // Shortcuts reference card
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader("快捷键")
            VStack(spacing: 0) {
                shortcutRow(title: "打开控制面板", keys: "⌘ ,")
                Divider().overlay(hairline)
                shortcutRow(title: "收起展开态灵动岛", keys: "Esc")
                Divider().overlay(hairline)
                shortcutRow(title: "关闭控制面板窗口", keys: "⌘ W")
                Divider().overlay(hairline)
                shortcutRow(title: "退出 Meniscus", keys: "⌘ Q")
            }
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.85)
            }
        }

        // Collapsible debug test triggers
        VStack(alignment: .leading, spacing: 9) {
            sectionHeader("调试")
            VStack(spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showDebugDemos.toggle()
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("发送测试通知")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(primaryText)
                            Text("快速预览不同来源与优先级的灵动岛提醒效果")
                                .font(.system(size: 11))
                                .foregroundStyle(mutedText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(mutedText)
                            .rotationEffect(.degrees(showDebugDemos ? 90 : 0))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showDebugDemos {
                    Divider().overlay(hairline)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        demoTriggerButton("T3 完成", kind: "t3-done")
                        demoTriggerButton("Antigravity 完成", kind: "agy-done")
                        demoTriggerButton("Codex 完成", kind: "codex-done")
                        demoTriggerButton("Codex 审批", kind: "codex-approval")
                        demoTriggerButton("微信消息", kind: "wechat")
                        demoTriggerButton("微光测试", kind: "default")
                    }
                    .padding(12)
                }
            }
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.85)
            }
        }
    }

    private func shortcutRow(title: String, keys: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(primaryText.opacity(0.9))
            Spacer()
            Text(keys)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(secondaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9.5)
    }

    private func demoTriggerButton(_ title: String, kind: String) -> some View {
        Button {
            store.controller.sendDemoNotice(kind: kind)
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(primaryText.opacity(0.88))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6.5)
                .background(Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Reusable Atoms

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(secondaryText)
    }

    private func statusDotPill(_ text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(secondaryText)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Color.white.opacity(0.05), in: Capsule())
    }

    private func compactPillButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(prominent ? Color.white : primaryText.opacity(0.86))
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    prominent ? accentBlue : Color.white.opacity(0.08),
                    in: Capsule()
                )
                .overlay {
                    if !prominent {
                        Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.75)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}
