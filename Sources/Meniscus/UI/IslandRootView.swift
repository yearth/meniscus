import MeniscusCore
import SwiftUI

struct IslandRootView: View {
    @Bindable var controller: IslandController
    let stageSize: CGSize

    var body: some View {
        TimelineView(.animation(paused: !controller.isAnimating)) { _ in
            let now = CACurrentMediaTime()
            let size = controller.currentSize(at: now)
            let contentAlpha = controller.currentContentOpacity(at: now)
            let liquidElapsed = now - controller.liquidStartTime
            let isFullyHidden = controller.isHiddenIdle && (!controller.isAnimating || size.height <= 4)

            ZStack(alignment: .top) {
                LiquidIslandCanvas(
                    surfaceSize: size,
                    isIndicator: controller.isIndicatorIdle,
                    isHidden: isFullyHidden,
                    unreadCount: controller.unreadCount,
                    liquid: controller.activeLiquid,
                    liquidElapsed: liquidElapsed,
                    glowColor: Color(hex: controller.activeGlowHex),
                    showRim: true
                )
                .frame(width: stageSize.width, height: stageSize.height)

                if !controller.isIndicatorIdle && !controller.isHiddenIdle {
                    let isExpanded = controller.mode == .expanded
                    let insetX: CGFloat = isExpanded ? 44 : (size.height <= 32 ? 26 : 34)
                    let topPad: CGFloat = isExpanded ? 6 : (size.height <= 32 ? 1 : 2)
                    foregroundContent(for: size)
                        .frame(
                            width: max(size.width - insetX, 40),
                            height: max(size.height - topPad - (isExpanded ? 8 : topPad), 16),
                            alignment: .center
                        )
                        .opacity(contentAlpha)
                        .padding(.top, topPad)
                        .clipped()
                }
            }
            .frame(width: stageSize.width, height: stageSize.height, alignment: .top)
        }
        .background(Color.clear)
    }

    @ViewBuilder
    private func foregroundContent(for size: CGSize) -> some View {
        switch controller.mode {
        case .idle:
            idleContent
        case .banner(let notice):
            bannerContent(notice)
        case .expanded:
            HistoryPanelView(controller: controller)
        }
    }

    private var idleContent: some View {
        let latest = controller.latestUnreadNotice
        let accent = Color(hex: latest?.accentHex ?? controller.activeGlowHex)

        return HStack(spacing: 7) {
            if controller.pixelMascot != .none {
                PixelSpriteView(
                    style: controller.pixelMascot,
                    accentColor: accent,
                    hasUnread: controller.unreadCount > 0,
                    animate: controller.animationsEnabled
                )
            } else {
                Circle()
                    .fill(controller.unreadCount > 0 ? accent : Color.white.opacity(0.35))
                    .frame(width: 5.5, height: 5.5)
            }

            if let latest, controller.unreadCount > 0 {
                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 1, height: 10)

                // Stacked custom icons with dark cutout rings (newest on the right)
                HStack(spacing: -4) {
                    ForEach(controller.unreadBadgeSources) { src in
                        SourceIconView(
                            sourceId: src.sourceId,
                            symbolName: src.symbolName,
                            accentHex: src.accentHex,
                            size: 14
                        )
                        .padding(1)
                        .background(Color(red: 0.055, green: 0.06, blue: 0.075), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    }
                }

                Text(compactPreviewText(for: latest))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)

                Spacer(minLength: 2)

                Text("\(controller.unreadCount)")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1)
                    .background(accent.opacity(0.20), in: Capsule())
                    .fixedSize()
            } else {
                Text("Meniscus")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(Color.white.opacity(0.46))

                Spacer(minLength: 0)

                Circle()
                    .fill(Color(red: 0.56, green: 0.74, blue: 0.96).opacity(0.45))
                    .frame(width: 4.5, height: 4.5)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func compactPreviewText(for notice: NoticeEvent) -> String {
        let title = notice.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = notice.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.isEmpty { return title }
        return "\(title) · \(body)"
    }

    private func bannerContent(_ notice: NoticeEvent) -> some View {
        let accent = Color(hex: notice.accentHex)
        let showSourceSuffix = !notice.sourceName.isEmpty
            && !notice.title.localizedCaseInsensitiveContains(notice.sourceName)

        return HStack(alignment: .center, spacing: 10) {
            SourceIconView(
                sourceId: notice.sourceId,
                symbolName: notice.symbolName,
                accentHex: notice.accentHex,
                size: 30
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 6) {
                    Text(notice.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if showSourceSuffix {
                        Text("· \(notice.sourceName)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    if notice.count > 1 {
                        Text("×\(notice.count)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(accent.opacity(0.18), in: Capsule())
                            .fixedSize()
                    }
                }
                if !notice.body.isEmpty {
                    Text(notice.body)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.76))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            Button {
                controller.activateNotice(notice)
            } label: {
                Text("打开")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(red: 0.06, green: 0.07, blue: 0.09))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4.5)
                    .background(Color.white.opacity(0.94), in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            controller.activateNotice(notice)
        }
    }
}
