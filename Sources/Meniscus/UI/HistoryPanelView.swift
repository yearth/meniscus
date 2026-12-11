import MeniscusCore
import SwiftUI

/// Widescreen two-column stage driven declaratively by `controller.theme`:
/// - Minimal single-row top bar (brand + compact icon source filters + music/settings actions)
/// - Left focus stage (either BrimDeck multi-stop NoticeGlow radial aura or Swiss flat matte card)
/// - Right frameless feed with contextual list controls (`unreadOnly`, `markAllRead`, `clear`)
struct HistoryPanelView: View {
    @Bindable var controller: IslandController
    @State private var hoveredNoticeId: UUID? = nil
    @State private var hoveredFilterKey: String? = nil
    @State private var hoveredFeedTool: String? = nil
    @State private var copiedNoticeId: UUID? = nil

    @MainActor private static let hhmmFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private var theme: IslandTheme { controller.theme }

    var body: some View {
        VStack(spacing: 8) {
            topBar
            GeometryReader { geo in
                let leftWidth = floor(geo.size.width * 0.53)
                HStack(spacing: 0) {
                    focusStage
                        .frame(width: leftWidth, height: geo.size.height)

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    theme.stage.dividerTopBottomColor,
                                    theme.stage.dividerCenterColor,
                                    theme.stage.dividerTopBottomColor
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 1)
                        .padding(.vertical, 6)

                    feedColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    // MARK: - Compact Single-Row Top Bar

    private var topBar: some View {
        let focusAccent = theme.resolvedAccent(from: controller.selectedNotice?.accentHex ?? "#60A5FA")
        let barCorner: CGFloat = theme.stage.usePillPrimaryButton ? 8 : 6

        return HStack(spacing: 8) {
            // Left: live pixel companion (obsidian) or minimal geometric status dot (flat) + brand
            Group {
                if theme.icon.prefersPixelMascot {
                    Button {
                        controller.cyclePixelMascot()
                    } label: {
                        brandLabel(focusAccent: focusAccent, barCorner: barCorner)
                    }
                    .buttonStyle(.plain)
                    .help("点击切换像素小动画")
                } else {
                    brandLabel(focusAccent: focusAccent, barCorner: barCorner)
                }
            }

            Spacer(minLength: 8)

            // Right: pure-icon segmented filter capsule (never truncates even with 5-6 sources)
            HStack(spacing: 2) {
                allFilterIconPill(isActive: controller.selectedSourceFilter == nil) {
                    controller.selectedSourceFilter = nil
                }
                ForEach(controller.sourceFilters.prefix(6), id: \.id) { source in
                    sourceFilterIconPill(
                        sourceId: source.id,
                        sourceName: source.name,
                        isActive: controller.selectedSourceFilter == source.id
                    ) {
                        controller.selectedSourceFilter = source.id
                    }
                }
            }
            .padding(2)
            .background(theme.stage.segmentContainerFill, in: RoundedRectangle(cornerRadius: barCorner, style: .continuous))
            .overlay {
                if !theme.stage.usePillPrimaryButton {
                    RoundedRectangle(cornerRadius: barCorner, style: .continuous)
                        .strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                }
            }

            // Minimal global tools: conditional Music stage toggle + Settings gear
            HStack(spacing: 4) {
                if controller.hasActiveMedia {
                    topIconButton(
                        systemName: "music.note",
                        active: controller.expandedFocus == .music,
                        help: controller.expandedFocus == .music ? "切回通知详情" : "查看正在播放"
                    ) {
                        controller.toggleExpandedFocus()
                    }
                }
                topIconButton(
                    systemName: "gearshape",
                    active: false,
                    help: "控制面板 (⌘,)"
                ) {
                    controller.openSettings()
                }
            }
        }
        .frame(height: 26)
    }

    private func brandLabel(focusAccent: Color, barCorner: CGFloat) -> some View {
        HStack(spacing: 6) {
            if theme.icon.prefersPixelMascot && controller.pixelMascot != .none {
                PixelSpriteView(
                    style: controller.pixelMascot,
                    accentColor: focusAccent,
                    hasUnread: controller.unreadCount > 0,
                    followAccentColor: controller.selectedNotice != nil,
                    animate: controller.animationsEnabled
                )
            } else if theme.icon.prefersPixelMascot {
                SourceIconView(sourceId: "meniscus", symbolName: "drop.fill", accentHex: "#60A5FA", size: 16, theme: theme)
            } else {
                Circle()
                    .fill(controller.selectedNotice != nil ? focusAccent : theme.stage.mutedText)
                    .frame(width: 6, height: 6)
            }
            Text("Meniscus")
                .font(.system(size: 11.5, weight: .semibold, design: theme.icon.prefersPixelMascot ? .rounded : .default))
                .foregroundStyle(theme.stage.primaryText.opacity(0.90))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(theme.stage.segmentContainerFill, in: RoundedRectangle(cornerRadius: barCorner, style: .continuous))
        .overlay {
            if !theme.stage.usePillPrimaryButton {
                RoundedRectangle(cornerRadius: barCorner, style: .continuous)
                    .strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
            }
        }
    }

    private func allFilterIconPill(isActive: Bool, action: @escaping () -> Void) -> some View {
        let segCorner: CGFloat = theme.stage.usePillPrimaryButton ? 6 : 4.5
        let isHovered = hoveredFilterKey == "__all__"

        return Button(action: action) {
            Image(systemName: isActive ? "square.grid.2x2.fill" : "square.grid.2x2")
                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(
                    isActive ? theme.stage.primaryText
                    : isHovered ? theme.stage.secondaryText
                    : theme.stage.mutedText
                )
                .frame(width: 24, height: 20)
                .background(
                    isActive ? theme.stage.segmentActiveFill
                    : isHovered ? theme.stage.hoveredRowFill
                    : Color.clear,
                    in: RoundedRectangle(cornerRadius: segCorner, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredFilterKey = hovering ? "__all__" : (hoveredFilterKey == "__all__" ? nil : hoveredFilterKey)
        }
        .help("全部通知（\(controller.notices.count) 条）")
    }

    private func sourceFilterIconPill(
        sourceId: String,
        sourceName: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let segCorner: CGFloat = theme.stage.usePillPrimaryButton ? 6 : 4.5
        let isHovered = hoveredFilterKey == sourceId
        let sample = controller.notices.first(where: { $0.sourceId == sourceId })
        let symbol = sample?.symbolName ?? NoticeEvent.defaultSymbol(for: sourceId, category: .info)
        let accentHex = sample?.accentHex ?? NoticeEvent.defaultAccent(for: sourceId, category: .info)
        let sourceUnread = controller.notices.contains(where: { $0.sourceId == sourceId && $0.unread })
        let sourceCount = controller.notices.reduce(0) { $0 + ($1.sourceId == sourceId ? 1 : 0) }
        let accent = theme.resolvedAccent(from: accentHex)

        return Button(action: action) {
            ZStack(alignment: .topTrailing) {
                SourceIconView(
                    sourceId: sourceId,
                    symbolName: symbol,
                    accentHex: accentHex,
                    size: 15,
                    showUnreadDot: false,
                    theme: theme
                )
                .opacity(isActive ? 1.0 : (isHovered ? 0.92 : 0.62))

                if sourceUnread && !isActive {
                    Circle()
                        .fill(accent)
                        .frame(width: 4.5, height: 4.5)
                        .offset(x: 2.5, y: -1.5)
                }
            }
            .frame(width: 24, height: 20)
            .background(
                isActive ? theme.stage.segmentActiveFill
                : isHovered ? theme.stage.hoveredRowFill
                : Color.clear,
                in: RoundedRectangle(cornerRadius: segCorner, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredFilterKey = hovering ? sourceId : (hoveredFilterKey == sourceId ? nil : hoveredFilterKey)
        }
        .help("\(sourceName)（\(sourceCount) 条）")
    }

    private func topIconButton(
        systemName: String,
        active: Bool,
        disabled: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(
                    disabled ? theme.stage.mutedText.opacity(0.45)
                    : active ? theme.stage.activeToolColor
                    : theme.stage.secondaryText.opacity(0.80)
                )
                .frame(width: 22, height: 22)
                .background {
                    if active {
                        if theme.stage.usePillPrimaryButton {
                            Circle().fill(theme.stage.activeToolColor.opacity(0.16))
                        } else {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(theme.stage.activeToolColor.opacity(0.14))
                        }
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - Left Focus Stage (NoticeGlow Aura or Swiss Flat Card)

    @ViewBuilder
    private var focusStage: some View {
        if controller.expandedFocus == .music, controller.hasActiveMedia {
            NowPlayingStageView(controller: controller)
        } else if let notice = controller.selectedNotice {
            let accent = theme.resolvedAccent(from: notice.accentHex)
            ZStack(alignment: .topLeading) {
                if theme.stage.enableNoticeGlowAura {
                    // BrimDeck NoticeGlow multi-stop radial ambient aura
                    RadialGradient(
                        stops: [
                            .init(color: accent.opacity(0.22), location: 0.0),
                            .init(color: accent.opacity(0.14), location: 0.50),
                            .init(color: accent.opacity(0.045), location: 0.82),
                            .init(color: Color.clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 0.24, y: 0.26),
                        startRadius: 4,
                        endRadius: 175
                    )
                    .animation(.easeOut(duration: 0.34), value: notice.id)
                    .clipShape(RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous))
                } else {
                    // Swiss flat matte surface card + 1px hairline border (zero radial fog)
                    RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous)
                        .fill(theme.stage.focusCardFill)
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous)
                                .strokeBorder(theme.stage.focusCardBorder, lineWidth: 0.85)
                        }
                }

                VStack(alignment: .leading, spacing: 10) {
                    // Subtle header line: tag on left, source on right
                    HStack(spacing: 6) {
                        if theme.stage.showFlatFocusAccentBar {
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .fill(accent)
                                .frame(width: 2.5, height: 10)
                        }
                        Text(notice.unread ? "未读" : "最新")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(notice.unread ? accent : theme.stage.mutedText)
                        Spacer()
                        Text("\(notice.sourceName) · \(relativeTime(notice.receivedAt))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.stage.mutedText)
                    }

                    // Hero emblem + title
                    HStack(spacing: 12) {
                        SourceIconView(
                            sourceId: notice.sourceId,
                            symbolName: notice.symbolName,
                            accentHex: notice.accentHex,
                            size: 42,
                            theme: theme
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(notice.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(theme.stage.primaryText)
                                    .lineLimit(1)
                                if notice.count > 1 {
                                    stageCountBadge("\(notice.count) 条", accent: accent)
                                }
                            }
                            Text(notice.sourceName)
                                .font(.system(size: 11))
                                .foregroundStyle(theme.stage.mutedText)
                        }
                    }

                    // Message body
                    ScrollView {
                        Text(notice.body.isEmpty ? "暂无正文内容，点击下方按钮打开来源应用查看详情。" : notice.body)
                            .font(.system(size: 12.5))
                            .lineSpacing(3)
                            .foregroundStyle(theme.stage.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)

                    Spacer(minLength: 0)

                    // Bottom action bar: delete & copy on left, primary action button on right
                    HStack(spacing: 8) {
                        stageActionButton(systemName: "trash", help: "删除此条") {
                            controller.removeNotice(notice)
                        }
                        stageActionButton(
                            systemName: copiedNoticeId == notice.id ? "checkmark" : "doc.on.doc",
                            tint: copiedNoticeId == notice.id ? theme.stage.successColor : theme.stage.secondaryText,
                            help: "复制内容"
                        ) {
                            controller.copyNoticeBody(notice)
                            copiedNoticeId = notice.id
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                if copiedNoticeId == notice.id { copiedNoticeId = nil }
                            }
                        }

                        Spacer()

                        Button {
                            controller.activateNotice(notice)
                        } label: {
                            Text("打开应用")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.stage.primaryButtonText)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6.5)
                                .background {
                                    if theme.stage.usePillPrimaryButton {
                                        Capsule().fill(theme.stage.primaryButtonFill)
                                    } else {
                                        RoundedRectangle(cornerRadius: theme.stage.primaryButtonCornerRadius, style: .continuous)
                                            .fill(theme.stage.primaryButtonFill)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .padding(.trailing, 8)
        } else {
            emptyFocusStage
                .padding(.trailing, 8)
        }
    }

    private var emptyFocusStage: some View {
        ZStack {
            if theme.stage.enableNoticeGlowAura {
                RadialGradient(
                    stops: [
                        .init(color: Color(hex: "#60A5FA").opacity(0.14), location: 0.0),
                        .init(color: Color.clear, location: 1.0)
                    ],
                    center: .center,
                    startRadius: 6,
                    endRadius: 120
                )
            } else {
                RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous)
                    .fill(theme.stage.focusCardFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous)
                            .strokeBorder(theme.stage.focusCardBorder, lineWidth: 0.85)
                    }
            }
            VStack(spacing: 10) {
                SourceIconView(sourceId: "meniscus", symbolName: "drop.fill", accentHex: "#60A5FA", size: 42, theme: theme)
                Text("水面平静，暂无新通知")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(theme.stage.mutedText)
                HStack(spacing: 6) {
                    emptyDemoButton("测 T3") { controller.sendDemoNotice(kind: "t3-done") }
                    emptyDemoButton("测 agy") { controller.sendDemoNotice(kind: "agy-done") }
                    emptyDemoButton("测微信") { controller.sendDemoNotice(kind: "wechat") }
                }
            }
        }
    }

    private func emptyDemoButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.stage.primaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(theme.stage.controlFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func stageCountBadge(_ text: String, accent: Color) -> some View {
        switch theme.stage.badgeStyle {
        case .tintedCapsule:
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(accent.opacity(0.18), in: Capsule())
                .fixedSize()
        case .flatHairlineTag:
            Text(text)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.stage.secondaryText)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(theme.stage.controlFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                }
                .fixedSize()
        }
    }

    private func stageActionButton(
        systemName: String,
        tint: Color? = nil,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let fg = tint ?? theme.stage.secondaryText
        return Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(fg)
                .frame(width: 28, height: 28)
                .background {
                    if theme.stage.usePillPrimaryButton {
                        Circle().fill(theme.stage.controlFill)
                    } else {
                        RoundedRectangle(cornerRadius: theme.stage.primaryButtonCornerRadius, style: .continuous)
                            .fill(theme.stage.controlFill)
                    }
                }
                .overlay {
                    if theme.stage.usePillPrimaryButton {
                        Circle().strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                    } else {
                        RoundedRectangle(cornerRadius: theme.stage.primaryButtonCornerRadius, style: .continuous)
                            .strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                    }
                }
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Right Frameless Feed Column

    private var feedColumn: some View {
        let items = controller.filteredNotices
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("通知")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.stage.primaryText)
                    Text(feedSummaryText(count: items.count))
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.stage.mutedText)
                }
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    feedHeaderToolButton(
                        id: "unread",
                        systemName: controller.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle",
                        active: controller.unreadOnly,
                        help: "仅看未读"
                    ) {
                        controller.unreadOnly.toggle()
                    }
                    feedHeaderToolButton(
                        id: "readAll",
                        systemName: "checkmark.circle",
                        active: false,
                        disabled: controller.unreadCount == 0,
                        help: "全部标为已读"
                    ) {
                        controller.markAllRead()
                    }
                    feedHeaderToolButton(
                        id: "clear",
                        systemName: "trash",
                        active: false,
                        disabled: controller.notices.isEmpty,
                        help: "清空当前列表"
                    ) {
                        controller.clearNotices()
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 3)

            if items.isEmpty {
                VStack {
                    Spacer()
                    Text("没有匹配的通知")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.stage.mutedText.opacity(0.75))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { notice in
                            feedRow(notice)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func feedSummaryText(count: Int) -> String {
        if controller.unreadCount > 0 {
            return "共 \(count) 条 · \(controller.unreadCount) 未读"
        }
        return "共 \(count) 条"
    }

    private func feedHeaderToolButton(
        id: String,
        systemName: String,
        active: Bool,
        disabled: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredFeedTool == id && !disabled
        return Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(
                    disabled ? theme.stage.mutedText.opacity(0.35)
                    : active ? theme.stage.activeToolColor
                    : isHovered ? theme.stage.primaryText.opacity(0.92)
                    : theme.stage.mutedText.opacity(0.85)
                )
                .frame(width: 20, height: 20)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(theme.stage.activeToolColor.opacity(0.15))
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(theme.stage.hoveredRowFill)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering in
            hoveredFeedTool = hovering ? id : (hoveredFeedTool == id ? nil : hoveredFeedTool)
        }
        .help(help)
    }

    private func feedRow(_ notice: NoticeEvent) -> some View {
        let isSelected = controller.selectedNotice?.id == notice.id
        let isHovered = hoveredNoticeId == notice.id
        let accent = theme.resolvedAccent(from: notice.accentHex)
        let r = theme.stage.rowCornerRadius

        return HStack(spacing: 9) {
            SourceIconView(
                sourceId: notice.sourceId,
                symbolName: notice.symbolName,
                accentHex: notice.accentHex,
                size: 26,
                showUnreadDot: notice.unread,
                theme: theme
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(notice.title)
                        .font(.system(size: 12, weight: isSelected || notice.unread ? .semibold : .medium))
                        .foregroundStyle(isSelected ? theme.stage.primaryText : theme.stage.primaryText.opacity(0.86))
                        .lineLimit(1)
                    if notice.count > 1 {
                        stageCountBadge("\(notice.count)", accent: accent)
                    }
                    Spacer(minLength: 4)
                    Text(relativeTime(notice.receivedAt))
                        .font(.system(size: 10))
                        .foregroundStyle(theme.stage.mutedText)
                        .fixedSize()
                }

                if !notice.body.isEmpty {
                    Text(notice.body)
                        .font(.system(size: 11))
                        .foregroundStyle(isSelected ? theme.stage.secondaryText.opacity(0.85) : theme.stage.mutedText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(theme.stage.selectedRowFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: r, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [theme.stage.selectedRowBorderTop, theme.stage.selectedRowBorderBottom],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    }
            } else if isHovered {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(theme.stage.hoveredRowFill)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            hoveredNoticeId = hovering ? notice.id : (hoveredNoticeId == notice.id ? nil : hoveredNoticeId)
        }
        .onTapGesture(count: 2) {
            controller.activateNotice(notice)
        }
        .onTapGesture(count: 1) {
            controller.selectNotice(notice)
        }
        .contextMenu {
            Button("打开应用") { controller.activateNotice(notice) }
            Button("复制内容") { controller.copyNoticeBody(notice) }
            Divider()
            Button("删除记录", role: .destructive) { controller.removeNotice(notice) }
        }
    }

    private func relativeTime(_ date: Date) -> String {
        let diff = Int(Date().timeIntervalSince(date))
        if diff < 15 { return "刚刚" }
        if diff < 60 { return "\(diff) 秒前" }
        if diff < 3600 { return "\(diff / 60) 分钟前" }
        return Self.hhmmFormatter.string(from: date)
    }
}
