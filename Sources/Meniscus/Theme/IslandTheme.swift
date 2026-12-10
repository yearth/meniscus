import MeniscusCore
import SwiftUI

/// Declarative visual theme describing every surface, motion effect, typography, and icon token.
/// Adding a third theme (such as light paper or frosted glass) only requires declaring a new
/// `IslandTheme` value and registering it in `ThemeRegistry.all`.
public struct IslandTheme: Sendable, Identifiable {
    public struct SurfaceTokens: Sendable {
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
            prefersPixelMascot: true,
            cutoutRingColor: Color(red: 0.055, green: 0.06, blue: 0.075),
            flatTileFill: Color(red: 0.08, green: 0.085, blue: 0.105),
            flatTileBorder: Color.white.opacity(0.12)
        )
    )

    /// Matte Swiss-dark minimalist flat theme (Braun / Vercel inspired):
    /// pure flat neutral charcoal surface, crisp 1px hairline borders, zero radial fog or neon bloom,
    /// flat 2D vector emblems, and restrained typographic hierarchy while keeping smooth spring sizing.
    static let swissFlat = IslandTheme(
        id: .swissFlat,
        displayName: "平面极简",
        shortDescription: "哑光深炭纯平 · 1px 细线与矢量徽标",
        menuSymbolName: "square.on.square",
        surface: SurfaceTokens(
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
            prefersPixelMascot: false,
            cutoutRingColor: Color(red: 0.067, green: 0.067, blue: 0.075),
            flatTileFill: Color(red: 0.115, green: 0.115, blue: 0.128),
            flatTileBorder: Color.white.opacity(0.11)
        )
    )
}

/// Central registry of all available visual themes.
/// Registering a new theme here automatically surfaces it in the menu bar, theme cycle button, and persistence layer.
public enum ThemeRegistry {
    public static let all: [IslandTheme] = [
        .obsidianLiquid,
        .swissFlat
    ]

    public static func resolve(_ id: IslandThemeID) -> IslandTheme {
        all.first(where: { $0.id == id }) ?? .obsidianLiquid
    }

    public static func next(after id: IslandThemeID) -> IslandTheme {
        let nextID = IslandThemeCatalog.nextID(after: id, in: all.map(\.id))
        return resolve(nextID)
    }
}
