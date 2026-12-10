import MeniscusCore
import SwiftUI

/// Declarative visual theme describing every surface, motion effect, typography, and icon token.
/// Adding another theme only requires declaring a new `IslandTheme` value and registering it in `ThemeRegistry.all`.
public struct IslandTheme: Sendable, Identifiable {
    public struct SurfaceTokens: Sendable {
        public let isLightSurface: Bool
        public let bodyTopColor: Color
        public let bodyBottomColor: Color
        public let shadowColor: Color
        public let shadowRadius: CGFloat
        public let shadowYOffset: CGFloat
        public let rimColor: Color
        public let rimWidth: CGFloat
        public let activeRimOpacity: Double
        public let activeRimWidth: CGFloat
        public let enableLiquidDeformation: Bool
        public let enableTrailingBeads: Bool
        public let enableBacklightBloom: Bool
        public let enableIndicatorDroplets: Bool
        public let indicatorColor: Color
        public let indicatorBaseOpacity: Double
        public let indicatorBoostOpacity: Double
        public let cornerRadiusScale: CGFloat
    }

    public struct StageTokens: Sendable {
        public let enableNoticeGlowAura: Bool
        public let focusCardFill: Color
        public let focusCardBorder: Color
        public let focusCardCornerRadius: CGFloat
        public let showFlatFocusAccentBar: Bool
        public let dividerTopBottomColor: Color
        public let dividerCenterColor: Color
        public let primaryText: Color
        public let secondaryText: Color
        public let mutedText: Color
        public let activeToolColor: Color
        public let successColor: Color
        public let controlFill: Color
        public let controlBorder: Color
        public let segmentContainerFill: Color
        public let segmentActiveFill: Color
        public let selectedRowFill: Color
        public let selectedRowBorderTop: Color
        public let selectedRowBorderBottom: Color
        public let hoveredRowFill: Color
        public let rowCornerRadius: CGFloat
        public let primaryButtonFill: Color
        public let primaryButtonText: Color
        public let usePillPrimaryButton: Bool
        public let primaryButtonCornerRadius: CGFloat
        public let badgeStyle: ThemeBadgeStyle
    }

    public struct IconTokens: Sendable {
        public let style: SourceIconStyle
        public let isLightAppearance: Bool
        public let prefersPixelMascot: Bool
        public let cutoutRingColor: Color
        public let flatTileFill: Color
        public let flatTileBorder: Color
    }

    public let id: IslandThemeID
    public let displayName: String
    public let shortDescription: String
    public let menuSymbolName: String
    public let surface: SurfaceTokens
    public let stage: StageTokens
    public let icon: IconTokens

    /// Adapts a source accent hex color for guaranteed contrast on light paper surfaces
    /// (e.g., T3's `#D4D4D8` silver becomes crisp graphite ink on warm off-white paper).
    public func resolvedAccent(from hex: String) -> Color {
        guard surface.isLightSurface else {
            return Color(hex: hex)
        }
        let (r, g, b) = Self.rgbComponents(from: hex)
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let saturation = maxC > 0 ? (maxC - minC) / maxC : 0
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b

        // Near-monochrome light accents (such as T3 #D4D4D8 or default #F0F3F8) become deep ink on paper.
        if saturation < 0.14 && luminance > 0.58 {
            return Color(red: 0.15, green: 0.15, blue: 0.17)
        }

        // Deepen bright saturated colors for editorial print contrast on light paper.
        if luminance > 0.48 {
            let factor = max(0.50, 0.44 / max(luminance, 0.01))
            return Color(red: r * factor, green: g * factor, blue: b * factor)
        }
        return Color(red: r, green: g, blue: b)
    }

    private static func rgbComponents(from hex: String) -> (Double, Double, Double) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        guard cleaned.count == 6 else { return (0.20, 0.20, 0.22) }
        return (
            Double((int >> 16) & 0xFF) / 255.0,
            Double((int >> 8) & 0xFF) / 255.0,
            Double(int & 0xFF) / 255.0
        )
    }
}

public extension IslandTheme {
    /// Default cold, glossy obsidian theme with BrimDeck liquid ripples, micro-beads,
    /// dual-layer backlight bloom, and multi-stop NoticeGlow radial stage aura.
    static let obsidianLiquid = IslandTheme(
        id: .obsidianLiquid,
        displayName: "黑曜液态",
        shortDescription: "冷感黑曜玻璃 · 液态波纹与双层背光",
        menuSymbolName: "sparkles",
        surface: SurfaceTokens(
            isLightSurface: false,
            bodyTopColor: Color(red: 0.04, green: 0.045, blue: 0.055),
            bodyBottomColor: Color(red: 0.08, green: 0.085, blue: 0.105),
            shadowColor: Color.black.opacity(0.45),
            shadowRadius: 14,
            shadowYOffset: 6,
            rimColor: Color.white.opacity(0.11),
            rimWidth: 1.0,
            activeRimOpacity: 0.78,
            activeRimWidth: 1.6,
            enableLiquidDeformation: true,
            enableTrailingBeads: true,
            enableBacklightBloom: true,
            enableIndicatorDroplets: true,
            indicatorColor: Color.white,
            indicatorBaseOpacity: 0.45,
            indicatorBoostOpacity: 0.45,
            cornerRadiusScale: 1.0
        ),
        stage: StageTokens(
            enableNoticeGlowAura: true,
            focusCardFill: Color.clear,
            focusCardBorder: Color.clear,
            focusCardCornerRadius: 14,
            showFlatFocusAccentBar: false,
            dividerTopBottomColor: Color.white.opacity(0.02),
            dividerCenterColor: Color.white.opacity(0.10),
            primaryText: Color.white,
            secondaryText: Color.white.opacity(0.84),
            mutedText: Color.white.opacity(0.45),
            activeToolColor: Color(hex: "#60A5FA"),
            successColor: Color(hex: "#34D399"),
            controlFill: Color.white.opacity(0.08),
            controlBorder: Color.white.opacity(0.08),
            segmentContainerFill: Color.white.opacity(0.06),
            segmentActiveFill: Color.white.opacity(0.16),
            selectedRowFill: Color.white.opacity(0.11),
            selectedRowBorderTop: Color.white.opacity(0.16),
            selectedRowBorderBottom: Color.white.opacity(0.03),
            hoveredRowFill: Color.white.opacity(0.05),
            rowCornerRadius: 10,
            primaryButtonFill: Color.white.opacity(0.95),
            primaryButtonText: Color(red: 0.05, green: 0.06, blue: 0.08),
            usePillPrimaryButton: true,
            primaryButtonCornerRadius: 999,
            badgeStyle: .tintedCapsule
        ),
        icon: IconTokens(
            style: .obsidianGlassPack,
            isLightAppearance: false,
            prefersPixelMascot: true,
            cutoutRingColor: Color(red: 0.055, green: 0.06, blue: 0.075),
            flatTileFill: Color(red: 0.08, green: 0.085, blue: 0.105),
            flatTileBorder: Color.white.opacity(0.12)
        )
    )

    /// Matte Swiss-dark minimalist flat theme (Braun / Vercel inspired):
    /// pure flat neutral charcoal surface, crisp 1px hairline borders, zero radial fog or neon bloom.
    static let swissFlat = IslandTheme(
        id: .swissFlat,
        displayName: "深炭极简",
        shortDescription: "哑光深炭纯平 · 1px 细线与矢量徽标",
        menuSymbolName: "square.on.square",
        surface: SurfaceTokens(
            isLightSurface: false,
            bodyTopColor: Color(red: 0.067, green: 0.067, blue: 0.075),
            bodyBottomColor: Color(red: 0.067, green: 0.067, blue: 0.075),
            shadowColor: Color.black.opacity(0.24),
            shadowRadius: 5,
            shadowYOffset: 2,
            rimColor: Color.white.opacity(0.10),
            rimWidth: 0.85,
            activeRimOpacity: 0.52,
            activeRimWidth: 1.15,
            enableLiquidDeformation: false,
            enableTrailingBeads: false,
            enableBacklightBloom: false,
            enableIndicatorDroplets: false,
            indicatorColor: Color.white,
            indicatorBaseOpacity: 0.36,
            indicatorBoostOpacity: 0.28,
            cornerRadiusScale: 0.84
        ),
        stage: StageTokens(
            enableNoticeGlowAura: false,
            focusCardFill: Color(red: 0.095, green: 0.095, blue: 0.106),
            focusCardBorder: Color.white.opacity(0.08),
            focusCardCornerRadius: 9,
            showFlatFocusAccentBar: true,
            dividerTopBottomColor: Color.white.opacity(0.07),
            dividerCenterColor: Color.white.opacity(0.07),
            primaryText: Color(red: 0.96, green: 0.96, blue: 0.97),
            secondaryText: Color(red: 0.82, green: 0.82, blue: 0.85),
            mutedText: Color(red: 0.54, green: 0.54, blue: 0.58),
            activeToolColor: Color(hex: "#60A5FA"),
            successColor: Color(hex: "#34D399"),
            controlFill: Color.white.opacity(0.05),
            controlBorder: Color.white.opacity(0.09),
            segmentContainerFill: Color.white.opacity(0.045),
            segmentActiveFill: Color.white.opacity(0.13),
            selectedRowFill: Color(red: 0.115, green: 0.115, blue: 0.128),
            selectedRowBorderTop: Color.white.opacity(0.10),
            selectedRowBorderBottom: Color.white.opacity(0.10),
            hoveredRowFill: Color.white.opacity(0.04),
            rowCornerRadius: 7,
            primaryButtonFill: Color(red: 0.95, green: 0.95, blue: 0.96),
            primaryButtonText: Color(red: 0.06, green: 0.06, blue: 0.07),
            usePillPrimaryButton: false,
            primaryButtonCornerRadius: 7,
            badgeStyle: .flatHairlineTag
        ),
        icon: IconTokens(
            style: .flatMinimalGlyph,
            isLightAppearance: false,
            prefersPixelMascot: false,
            cutoutRingColor: Color(red: 0.067, green: 0.067, blue: 0.075),
            flatTileFill: Color(red: 0.115, green: 0.115, blue: 0.128),
            flatTileBorder: Color.white.opacity(0.11)
        )
    )

    /// Editorial warm gallery-paper light minimalist theme (Dieter Rams / Linear Light inspired):
    /// warm matte off-white paper shell (#F5F4F0), crisp elevated pure-white cards, deep carbon ink
    /// typography, solid black primary actions, and flat 2D print-contrast emblems.
    static let paperMinimal = IslandTheme(
        id: .paperMinimal,
        displayName: "素纸极简",
        shortDescription: "温润浅色纸感 · 墨色排版与纯平徽标",
        menuSymbolName: "doc.plaintext",
        surface: SurfaceTokens(
            isLightSurface: true,
            bodyTopColor: Color(red: 0.961, green: 0.957, blue: 0.941),
            bodyBottomColor: Color(red: 0.949, green: 0.943, blue: 0.922),
            shadowColor: Color.black.opacity(0.18),
            shadowRadius: 11,
            shadowYOffset: 4,
            rimColor: Color.black.opacity(0.11),
            rimWidth: 0.9,
            activeRimOpacity: 0.65,
            activeRimWidth: 1.4,
            enableLiquidDeformation: false,
            enableTrailingBeads: false,
            enableBacklightBloom: false,
            enableIndicatorDroplets: false,
            indicatorColor: Color(red: 0.12, green: 0.12, blue: 0.14),
            indicatorBaseOpacity: 0.42,
            indicatorBoostOpacity: 0.35,
            cornerRadiusScale: 0.86
        ),
        stage: StageTokens(
            enableNoticeGlowAura: false,
            focusCardFill: Color.white,
            focusCardBorder: Color.black.opacity(0.085),
            focusCardCornerRadius: 10,
            showFlatFocusAccentBar: true,
            dividerTopBottomColor: Color.black.opacity(0.07),
            dividerCenterColor: Color.black.opacity(0.09),
            primaryText: Color(red: 0.09, green: 0.09, blue: 0.105),
            secondaryText: Color(red: 0.28, green: 0.28, blue: 0.31),
            mutedText: Color(red: 0.48, green: 0.48, blue: 0.52),
            activeToolColor: Color(red: 0.11, green: 0.31, blue: 0.85),
            successColor: Color(red: 0.08, green: 0.50, blue: 0.24),
            controlFill: Color.black.opacity(0.045),
            controlBorder: Color.black.opacity(0.095),
            segmentContainerFill: Color(red: 0.914, green: 0.906, blue: 0.882),
            segmentActiveFill: Color.white,
            selectedRowFill: Color.white,
            selectedRowBorderTop: Color.black.opacity(0.10),
            selectedRowBorderBottom: Color.black.opacity(0.10),
            hoveredRowFill: Color.black.opacity(0.04),
            rowCornerRadius: 8,
            primaryButtonFill: Color(red: 0.09, green: 0.09, blue: 0.105),
            primaryButtonText: Color.white,
            usePillPrimaryButton: false,
            primaryButtonCornerRadius: 7,
            badgeStyle: .flatHairlineTag
        ),
        icon: IconTokens(
            style: .flatMinimalGlyph,
            isLightAppearance: true,
            prefersPixelMascot: false,
            cutoutRingColor: Color(red: 0.961, green: 0.957, blue: 0.941),
            flatTileFill: Color(red: 0.918, green: 0.910, blue: 0.886),
            flatTileBorder: Color.black.opacity(0.09)
        )
    )
}

/// Central registry of all available visual themes.
/// Registering a new theme here automatically surfaces it in the menu bar, theme cycle button, and persistence layer.
public enum ThemeRegistry {
    public static let all: [IslandTheme] = [
        .obsidianLiquid,
        .swissFlat,
        .paperMinimal
    ]

    public static func resolve(_ id: IslandThemeID) -> IslandTheme {
        all.first(where: { $0.id == id }) ?? .obsidianLiquid
    }

    public static func next(after id: IslandThemeID) -> IslandTheme {
        let nextID = IslandThemeCatalog.nextID(after: id, in: all.map(\.id))
        return resolve(nextID)
    }
}
