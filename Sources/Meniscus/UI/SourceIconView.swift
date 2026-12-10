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
        let key = canonicalKey(for: sourceId)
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

    private func canonicalKey(for sourceId: String) -> String {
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

    var body: some View {
        let accent = Color(hex: accentHex)
        let corner = size * 0.25

        ZStack(alignment: .topTrailing) {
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

            if showUnreadDot {
                let dotSize = max(6.0, size * 0.22)
                Circle()
                    .fill(accent)
                    .frame(width: dotSize, height: dotSize)
                    .overlay {
                        Circle()
                            .strokeBorder(Color(red: 0.05, green: 0.055, blue: 0.075), lineWidth: 1.5)
                    }
                    .offset(x: dotSize * 0.28, y: -dotSize * 0.22)
            }
        }
        .frame(width: size, height: size)
    }
}
