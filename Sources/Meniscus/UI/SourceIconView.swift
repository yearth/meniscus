import AppKit
import MeniscusCore
import SwiftUI

/// Loads unified custom obsidian-glass icon pack from bundle resources (`Resources/Icons/<key>.png`)
/// with continuous macOS squircle masking and crisp specular rim highlight.
@MainActor
final class IconPackCache {
    static let shared = IconPackCache()
    private var cache: [String: NSImage] = [:]

    func image(for sourceId: String) -> NSImage? {
        let key = Self.canonicalKey(for: sourceId)
        if let hit = cache[key] { return hit }

        let candidates: [URL] = [
            Bundle.main.resourceURL?.appendingPathComponent("Icons/\(key).png"),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Icons/\(key).png"),
            URL(fileURLWithPath: CommandLine.arguments[0])
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/Icons/\(key).png")
        ].compactMap { $0 }

        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            if let img = NSImage(contentsOf: url) {
                cache[key] = img
                return img
            }
        }
        return nil
    }

    static func canonicalKey(for sourceId: String) -> String {
        switch sourceId.lowercased() {
        case "wechat", "weixin": return "wechat"
        case "codex", "openai": return "codex"
        case "feishu", "lark": return "feishu"
        case "t3", "t3-code", "t3code": return "t3"
        case "agy", "antigravity": return "agy"
        case "meniscus": return "meniscus"
        default: return sourceId.lowercased()
        }
    }
}

struct SourceIconView: View {
    let sourceId: String
    let symbolName: String
    let accentHex: String
    let size: CGFloat
    var showUnreadDot: Bool = false
    var theme: IslandTheme = .obsidianLiquid

    var body: some View {
        let accent = theme.resolvedAccent(from: accentHex)
        let corner = theme.icon.style == .flatMinimalGlyph ? size * 0.22 : size * 0.25

        ZStack(alignment: .topTrailing) {
            Group {
                switch theme.icon.style {
                case .obsidianGlassPack:
                    obsidianGlassTile(accent: accent, corner: corner)
                case .flatMinimalGlyph:
                    flatMinimalTile(accent: accent, corner: corner)
                }
            }

            if showUnreadDot {
                let dotSize = max(6.0, size * 0.22)
                Circle()
                    .fill(accent)
                    .frame(width: dotSize, height: dotSize)
                    .overlay {
                        Circle()
                            .strokeBorder(theme.icon.cutoutRingColor, lineWidth: 1.5)
                    }
                    .offset(x: dotSize * 0.28, y: -dotSize * 0.22)
            }
        }
        .frame(width: size, height: size)
    }

    // MARK: - Obsidian Glass Pack (3D volumetric PNG + specular rim)

    private func obsidianGlassTile(accent: Color, corner: CGFloat) -> some View {
        Group {
            if let nsImage = IconPackCache.shared.image(for: sourceId) {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [accent.opacity(0.32), Color(red: 0.05, green: 0.06, blue: 0.09)],
                                center: .center,
                                startRadius: 1,
                                endRadius: size * 0.72
                            )
                        )
                    Image(systemName: symbolName)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: size, height: size)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: size >= 32 ? 0.9 : 0.65
                )
        }
    }

    // MARK: - Swiss Flat Minimalist 2D Vector Emblems

    private func flatMinimalTile(accent: Color, corner: CGFloat) -> some View {
        let key = IconPackCache.canonicalKey(for: sourceId)

        return ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(flatTileBackground(for: key))
            flatGlyph(for: key, accent: accent)
        }
        .frame(width: size, height: size)
        .overlay {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(theme.icon.flatTileBorder, lineWidth: size >= 32 ? 0.85 : 0.65)
        }
    }

    private func flatTileBackground(for key: String) -> Color {
        if theme.icon.isLightAppearance {
            switch key {
            case "t3": return Color(red: 0.095, green: 0.095, blue: 0.108)
            case "wechat": return Color(red: 0.902, green: 0.965, blue: 0.925)
            case "agy": return Color(red: 0.929, green: 0.933, blue: 0.992)
            case "codex": return Color(red: 0.910, green: 0.941, blue: 0.988)
            case "feishu": return Color(red: 0.898, green: 0.953, blue: 0.988)
            default: return theme.icon.flatTileFill
            }
        }
        switch key {
        case "wechat": return Color(red: 0.086, green: 0.133, blue: 0.102)
        case "agy": return Color(red: 0.106, green: 0.106, blue: 0.149)
        case "codex": return Color(red: 0.098, green: 0.114, blue: 0.137)
        case "feishu": return Color(red: 0.086, green: 0.122, blue: 0.149)
        case "t3": return Color(red: 0.102, green: 0.102, blue: 0.114)
        default: return theme.icon.flatTileFill
        }
    }

    @ViewBuilder
    private func flatGlyph(for key: String, accent: Color) -> some View {
        let isLight = theme.icon.isLightAppearance
        switch key {
        case "t3":
            Text("T3")
                .font(.system(size: max(size * 0.42, 7.5), weight: .bold, design: .default))
                .tracking(-0.4)
                .foregroundStyle(Color(red: 0.96, green: 0.96, blue: 0.97))

        case "codex":
            Text(">_")
                .font(.system(size: max(size * 0.40, 7.5), weight: .bold, design: .monospaced))
                .foregroundStyle(isLight ? Color(red: 0.11, green: 0.31, blue: 0.85) : Color(red: 0.58, green: 0.77, blue: 0.99))

        case "agy":
            FlatAntigravityMark()
                .fill(isLight ? Color(red: 0.26, green: 0.22, blue: 0.79) : Color(red: 0.65, green: 0.71, blue: 0.99))
                .frame(width: size * 0.54, height: size * 0.54)

        case "wechat":
            Image(systemName: "message.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(isLight ? Color(red: 0.08, green: 0.50, blue: 0.24) : Color(red: 0.29, green: 0.87, blue: 0.50))

        case "feishu":
            Image(systemName: "paperplane.fill")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(isLight ? Color(red: 0.01, green: 0.41, blue: 0.63) : Color(red: 0.22, green: 0.74, blue: 0.97))

        case "meniscus":
            FlatMeniscusMark()
                .stroke(
                    isLight ? Color(red: 0.11, green: 0.11, blue: 0.13) : Color(red: 0.88, green: 0.90, blue: 0.94),
                    style: StrokeStyle(lineWidth: max(size * 0.085, 1.3), lineCap: .round)
                )
                .frame(width: size * 0.56, height: size * 0.36)

        default:
            Image(systemName: symbolName)
                .font(.system(size: size * 0.44, weight: .medium))
                .foregroundStyle(accent)
        }
    }
}

/// Crisp 2D upward delta chevron + levitating orbital dot for Antigravity in flat theme.
private struct FlatAntigravityMark: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()

        // Upward chevron arch
        p.move(to: CGPoint(x: w * 0.50, y: h * 0.08))
        p.addLine(to: CGPoint(x: w * 0.92, y: h * 0.80))
        p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.80))
        p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.42))
        p.addLine(to: CGPoint(x: w * 0.28, y: h * 0.80))
        p.addLine(to: CGPoint(x: w * 0.08, y: h * 0.80))
        p.closeSubpath()

        // Floating orbital dot
        let dotR = min(w, h) * 0.115
        let dotRect = CGRect(x: w * 0.50 - dotR, y: h * 0.81 - dotR, width: dotR * 2, height: dotR * 2)
        p.addEllipse(in: dotRect)
        return p
    }
}

/// Minimalist concave meniscus curve emblem for flat theme.
private struct FlatMeniscusMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.15))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.15),
            control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.15)
        )
        return p
    }
}
