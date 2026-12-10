import AppKit
import MeniscusCore
import SwiftUI

/// Left-column expanded Now Playing focus stage adapting seamlessly to all Meniscus themes
/// (Obsidian Liquid, Swiss Flat Dark, Paper Minimal).
struct NowPlayingStageView: View {
    @Bindable var controller: IslandController

    private var theme: IslandTheme { controller.theme }

    var body: some View {
        if let media = controller.mediaState {
            let accent = theme.resolvedAccent(from: media.isPlaying ? "#818CF8" : "#94A3B8")

            ZStack(alignment: .topLeading) {
                if theme.stage.enableNoticeGlowAura {
                    RadialGradient(
                        stops: [
                            .init(color: accent.opacity(0.22), location: 0.0),
                            .init(color: accent.opacity(0.12), location: 0.52),
                            .init(color: accent.opacity(0.03), location: 0.84),
                            .init(color: Color.clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 0.24, y: 0.28),
                        startRadius: 4,
                        endRadius: 175
                    )
                    .clipShape(RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous)
                        .fill(theme.stage.focusCardFill)
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.stage.focusCardCornerRadius, style: .continuous)
                                .strokeBorder(theme.stage.focusCardBorder, lineWidth: 0.85)
                        }
                }

                VStack(alignment: .leading, spacing: 10) {
                    // Header: playing status + source + elapsed/duration
                    HStack(spacing: 6) {
                        if theme.stage.showFlatFocusAccentBar {
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .fill(accent)
                                .frame(width: 2.5, height: 10)
                        }
                        Text(media.isPlaying ? "正在播放" : "已暂停")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(media.isPlaying ? accent : theme.stage.mutedText)
                        Text("· \(NowPlayingService.friendlySourceName(for: media.bundleIdentifier))")
                            .font(.system(size: 10))
                            .foregroundStyle(theme.stage.mutedText)
                            .lineLimit(1)
                        Spacer()
                        if media.duration > 0 {
                            Text("\(formatTime(controller.mediaElapsed)) / \(formatTime(media.duration))")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.stage.mutedText)
                                .fixedSize()
                        }
                    }

                    // Hero row: album artwork + title / artist
                    HStack(spacing: 12) {
                        artworkTile(accent: accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(media.title)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(theme.stage.primaryText)
                                .lineLimit(1)
                            Text(artistAlbumLine(for: media))
                                .font(.system(size: 11.5))
                                .foregroundStyle(theme.stage.mutedText)
                                .lineLimit(1)
                        }
                    }

                    // Synced lyric lines preview (2 lines: current + upcoming)
                    lyricPreviewBox(accent: accent)

                    Spacer(minLength: 0)

                    // Interactive progress bar
                    if media.duration > 0 {
                        progressBar(elapsed: controller.mediaElapsed, duration: media.duration, accent: accent)
                    }

                    // Bottom transport bar + open player button
                    HStack(spacing: 8) {
                        transportButton(systemName: "backward.fill", help: "上一首") {
                            controller.previousTrack()
                        }
                        transportButton(
                            systemName: media.isPlaying ? "pause.fill" : "play.fill",
                            prominent: true,
                            help: media.isPlaying ? "暂停" : "播放"
                        ) {
                            controller.togglePlayPause()
                        }
                        transportButton(systemName: "forward.fill", help: "下一首") {
                            controller.nextTrack()
                        }

                        Spacer()

                        if media.bundleIdentifier != nil {
                            Button {
                                controller.openMediaPlayerApp()
                            } label: {
                                Text("打开播放器")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(theme.stage.primaryButtonText)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 6)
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
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .padding(.trailing, 8)
        }
    }

    private func artworkTile(accent: Color) -> some View {
        let corner: CGFloat = theme.stage.usePillPrimaryButton ? 11 : 8
        return Group {
            if let img = controller.mediaArtwork {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(theme.stage.controlFill)
                    Image(systemName: "music.note")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: 46, height: 46)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(theme.stage.controlBorder, lineWidth: 0.85)
        }
    }

    @ViewBuilder
    private func lyricPreviewBox(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let current = controller.currentLyricText {
                Text(current)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.stage.primaryText)
                    .lineLimit(1)
                    .id("cur-\(current)")
                    .transition(.opacity)
                    .animation(.easeOut(duration: 0.22), value: current)

                if let next = controller.nextLyricText {
                    Text(next)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.stage.mutedText)
                        .lineLimit(1)
                }
            } else if controller.isLoadingLyrics {
                Text("正在匹配同步歌词…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.stage.mutedText)
            } else {
                Text("纯音乐 · 暂无同步歌词")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.stage.mutedText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            theme.stage.controlFill.opacity(theme.surface.isLightSurface ? 0.9 : 0.7),
            in: RoundedRectangle(cornerRadius: theme.stage.rowCornerRadius, style: .continuous)
        )
        .overlay {
            if !theme.stage.enableNoticeGlowAura {
                RoundedRectangle(cornerRadius: theme.stage.rowCornerRadius, style: .continuous)
                    .strokeBorder(theme.stage.controlBorder, lineWidth: 0.65)
            }
        }
    }

    private func progressBar(elapsed: Double, duration: Double, accent: Color) -> some View {
        let ratio = min(max(elapsed / max(duration, 1), 0), 1)
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(theme.stage.controlBorder.opacity(1.3))
                    .frame(height: 3.5)
                Capsule()
                    .fill(accent)
                    .frame(width: max(3.5, geo.size.width * ratio), height: 3.5)
            }
            .frame(height: 10)
            .contentShape(Rectangle())
            .onTapGesture { loc in
                let targetRatio = min(max(loc.x / max(geo.size.width, 1), 0), 1)
                controller.seekMedia(to: targetRatio * duration)
            }
        }
        .frame(height: 10)
    }

    private func transportButton(
        systemName: String,
        prominent: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: prominent ? 12 : 11, weight: .semibold))
                .foregroundStyle(prominent ? theme.stage.primaryButtonText : theme.stage.primaryText)
                .frame(width: 28, height: 28)
                .background {
                    let fill = prominent ? theme.stage.primaryButtonFill : theme.stage.controlFill
                    if theme.stage.usePillPrimaryButton {
                        Circle().fill(fill)
                    } else {
                        RoundedRectangle(cornerRadius: theme.stage.primaryButtonCornerRadius, style: .continuous)
                            .fill(fill)
                    }
                }
                .overlay {
                    if !prominent {
                        if theme.stage.usePillPrimaryButton {
                            Circle().strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                        } else {
                            RoundedRectangle(cornerRadius: theme.stage.primaryButtonCornerRadius, style: .continuous)
                                .strokeBorder(theme.stage.controlBorder, lineWidth: 0.75)
                        }
                    }
                }
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func artistAlbumLine(for media: MediaPlaybackState) -> String {
        if !media.artist.isEmpty && !media.album.isEmpty && media.album != media.title {
            return "\(media.artist) · \(media.album)"
        }
        if !media.artist.isEmpty { return media.artist }
        return media.album.isEmpty ? "未知艺人" : media.album
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
