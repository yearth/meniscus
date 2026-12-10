import Foundation

/// Extensible identifier for visual themes.
/// Using a string-backed identifier instead of a closed enum allows future themes
/// (e.g. light paper, frosted glass, retro) to be registered without breaking persisted preferences.
public struct IslandThemeID: RawRepresentable, Hashable, Codable, Sendable, Identifiable {
    public let rawValue: String
    public var id: String { rawValue }

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let obsidianLiquid = IslandThemeID(rawValue: "obsidian-liquid")
    public static let swissFlat = IslandThemeID(rawValue: "swiss-flat")
    public static let paperMinimal = IslandThemeID(rawValue: "paper-minimal")
}

/// Controls how source icons render under a given theme.
public enum SourceIconStyle: String, Sendable, Equatable {
    /// 3D obsidian-glass custom PNG icon pack with specular rim highlights.
    case obsidianGlassPack
    /// Pure 2D matte flat tile with crisp geometric vector glyphs / Swiss monograms.
    case flatMinimalGlyph
}

/// Controls how numeric count / status pills render under a given theme.
public enum ThemeBadgeStyle: String, Sendable, Equatable {
    case tintedCapsule
    case flatHairlineTag
}

/// Core metadata helpers for built-in themes (UI-agnostic, testable in MeniscusCore).
public enum IslandThemeCatalog {
    public static let defaultID: IslandThemeID = .obsidianLiquid
    public static let builtInIDs: [IslandThemeID] = [
        .obsidianLiquid,
        .swissFlat,
        .paperMinimal
    ]

    public static func resolveID(_ rawValue: String?, available: [IslandThemeID] = builtInIDs) -> IslandThemeID {
        guard let rawValue, !rawValue.isEmpty else {
            return available.first ?? defaultID
        }
        let candidate = IslandThemeID(rawValue: rawValue)
        if available.contains(candidate) {
            return candidate
        }
        return available.first ?? defaultID
    }

    public static func nextID(after current: IslandThemeID, in available: [IslandThemeID] = builtInIDs) -> IslandThemeID {
        guard !available.isEmpty else { return defaultID }
        guard let idx = available.firstIndex(of: current) else {
            return available[0]
        }
        return available[(idx + 1) % available.count]
    }
}
