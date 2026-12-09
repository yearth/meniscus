import MeniscusCore
import SwiftUI

/// BrimDeck-inspired widescreen two-column stage:
/// - Compact single-row top bar (live pixel mascot + segmented source filters)
/// - Left focus stage with multi-stop NoticeGlow ambient aura, full message body, and crisp white primary action pill
/// - Right frameless feed where only the active/hovered item lifts softly off the dark surface
struct HistoryPanelView: View {
    @Bindable var controller: IslandController
    @State private var hoveredNoticeId: UUID? = nil
    @State private var copiedNoticeId: UUID? = nil

    @MainActor private static let hhmmFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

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
                                colors: [Color.white.opacity(0.02), Color.white.opacity(0.10), Color.white.opacity(0.02)],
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
        let focusAccent = Color(hex: controller.selectedNotice?.accentHex ?? "#60A5FA")

        return HStack(spacing: 8) {
            // Left: live pixel companion (clickable to cycle styles) + brand
            Button {
                controller.cyclePixelMascot()
            } label: {
                HStack(spacing: 6) {
                    if controller.pixelMascot != .none {
                        PixelSpriteView(
                            style: controller.pixelMascot,
                            accentColor: focusAccent,
                            hasUnread: controller.unreadCount > 0,
                            followAccentColor: controller.selectedNotice != nil,
                            animate: controller.animationsEnabled
                        )
                    } else {
                        SourceIconView(sourceId: "meniscus", symbolName: "drop.fill", accentHex: "#60A5FA", size: 16)
                    }
                    Text("Meniscus")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.86))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("点击切换像素小动画")

            Spacer(minLength: 8)

            // Right: segmented filter capsule
            HStack(spacing: 2) {
                segmentButton("全部", isActive: controller.selectedSourceFilter == nil) {
                    controller.selectedSourceFilter = nil
                }
                ForEach(controller.sourceFilters.prefix(3), id: \.id) { source in
                    segmentButton(source.name, isActive: controller.selectedSourceFilter == source.id) {
                        controller.selectedSourceFilter = source.id
                    }
                }
            }
            .padding(2)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            // Quick tools
            HStack(spacing: 4) {
                topIconButton(
                    systemName: controller.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle",
                    active: controller.unreadOnly,
                    help: "仅看未读"
                ) {
                    controller.unreadOnly.toggle()
                }
                topIconButton(
                    systemName: "checkmark.circle",
                    active: false,
                    disabled: controller.unreadCount == 0,
                    help: "全部标为已读"
                ) {
                    controller.markAllRead()
                }
                topIconButton(
                    systemName: "trash",
                    active: false,
                    disabled: controller.notices.isEmpty,
                    help: "清空当前列表"
                ) {
                    controller.clearNotices()
                }
            }
        }
        .frame(height: 26)
    }

    private func segmentButton(_ title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .white : Color.white.opacity(0.55))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    isActive ? Color.white.opacity(0.16) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
        }
        .buttonStyle(.plain)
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
                    disabled ? Color.white.opacity(0.22)
                    : active ? Color(hex: "#60A5FA")
                    : Color.white.opacity(0.66)
                )
                .frame(width: 22, height: 22)
                .background(active ? Color(hex: "#60A5FA").opacity(0.16) : Color.clear, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - Left Focus Stage (NoticeGlow Aura + Detail + Primary Action)

    @ViewBuilder
    private var focusStage: some View {
        if let notice = controller.selectedNotice {
            let accent = Color(hex: notice.accentHex)
            ZStack(alignment: .topLeading) {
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
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    // Subtle header line: tag on left, source on right
                    HStack {
                        Text(notice.unread ? "未读" : "最新")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(notice.unread ? accent : Color.white.opacity(0.45))
                        Spacer()
                        Text("\(notice.sourceName) · \(relativeTime(notice.receivedAt))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }

                    // Hero emblem + title
                    HStack(spacing: 12) {
                        SourceIconView(
                            sourceId: notice.sourceId,
                            symbolName: notice.symbolName,
                            accentHex: notice.accentHex,
                            size: 42
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(notice.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if notice.count > 1 {
                                    Text("\(notice.count) 条")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .foregroundStyle(accent)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(accent.opacity(0.18), in: Capsule())
                                        .fixedSize()
                                }
                            }
                            Text(notice.sourceName)
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.50))
                        }
                    }

                    // Message body
                    ScrollView {
                        Text(notice.body.isEmpty ? "暂无正文内容，点击下方按钮打开来源应用查看详情。" : notice.body)
                            .font(.system(size: 12.5))
                            .lineSpacing(3)
                            .foregroundStyle(Color.white.opacity(0.84))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)

                    Spacer(minLength: 0)

                    // Bottom action bar: circular delete & copy on left, bright white primary pill on right
                    HStack(spacing: 8) {
                        circleActionButton(systemName: "trash", help: "删除此条") {
                            controller.removeNotice(notice)
                        }
                        circleActionButton(
                            systemName: copiedNoticeId == notice.id ? "checkmark" : "doc.on.doc",
                            tint: copiedNoticeId == notice.id ? Color(hex: "#34D399") : Color.white.opacity(0.78),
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
                                .foregroundStyle(Color(red: 0.05, green: 0.06, blue: 0.08))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6.5)
                                .background(Color.white.opacity(0.95), in: Capsule())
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
            RadialGradient(
                stops: [
                    .init(color: Color(hex: "#60A5FA").opacity(0.14), location: 0.0),
                    .init(color: Color.clear, location: 1.0)
                ],
                center: .center,
                startRadius: 6,
                endRadius: 120
            )
            VStack(spacing: 10) {
                SourceIconView(sourceId: "meniscus", symbolName: "drop.fill", accentHex: "#60A5FA", size: 42)
                Text("水面平静，暂无新通知")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.58))
                HStack(spacing: 8) {
                    Button("测 Codex") { controller.sendDemoNotice(kind: "codex-done") }
                    Button("测微信") { controller.sendDemoNotice(kind: "wechat") }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(Color.white.opacity(0.75))
            }
        }
    }

    private func circleActionButton(
        systemName: String,
        tint: Color = Color.white.opacity(0.76),
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(Color.white.opacity(0.08), in: Circle())
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                }
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Right Frameless Feed Column

    private var feedColumn: some View {
        let items = controller.filteredNotices
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("通知")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(feedSummaryText(count: items.count))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.42))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)

            if items.isEmpty {
                VStack {
                    Spacer()
                    Text("没有匹配的通知")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.35))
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

    private func feedRow(_ notice: NoticeEvent) -> some View {
        let isSelected = controller.selectedNotice?.id == notice.id
        let isHovered = hoveredNoticeId == notice.id
        let accent = Color(hex: notice.accentHex)

        return HStack(spacing: 9) {
            SourceIconView(
                sourceId: notice.sourceId,
                symbolName: notice.symbolName,
                accentHex: notice.accentHex,
                size: 26,
                showUnreadDot: notice.unread
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(notice.title)
                        .font(.system(size: 12, weight: isSelected || notice.unread ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .white : Color.white.opacity(0.86))
                        .lineLimit(1)
                    if notice.count > 1 {
                        Text("\(notice.count)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 0.5)
                            .background(accent.opacity(0.16), in: Capsule())
                            .fixedSize()
                    }
                    Spacer(minLength: 4)
                    Text(relativeTime(notice.receivedAt))
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.38))
                        .fixedSize()
                }

                if !notice.body.isEmpty {
                    Text(notice.body)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(isSelected ? 0.68 : 0.46))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.11))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.16), Color.white.opacity(0.03)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    }
            } else if isHovered {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.05))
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
