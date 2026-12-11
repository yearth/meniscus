<div align="center">

<img src="docs/assets/logo.png" width="96" alt="Meniscus Logo" />

# Meniscus

**A liquid Dynamic Island notification hub & live lyric mini-player for macOS.**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/yearth/meniscus)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![Zero Xcode](https://img.shields.io/badge/Build-CLI%20Only-10B981?style=flat-square)](#quick-start)
[![License: MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)](./LICENSE)

**English** · [简体中文](./README.zh-CN.md)

<br />

<img src="docs/assets/hero-demo.gif" width="760" alt="Meniscus live demo: liquid ripple alert, expanded two-column stage, live theme switch, and Now Playing player" />

</div>

---

**Meniscus** docks cleanly along the top edge of your Mac — seamlessly fitting both MacBook physical notches and notchless external displays. Built in pure native Swift, SwiftUI, and AppKit (no Xcode required), it brings **AI coding agents** (**T3 Code**, **Codex**, **Antigravity / `agy`**), **WeChat**, and **system-wide Now Playing synced lyrics** together in one calm, expressive surface.

## Highlights

### Viscous Liquid Physics & Instant Alerts

Inspired by [BrimDeck](https://github.com/MoFeng2223/BrimDeck)'s motion math — featuring `Bounce` (0.32% micro-overshoot), `Drawer` (0.75× crisp close), `MoveTurn` mid-flight reversal, symmetric Gaussian boundary ripples, trailing micro-beads, and a dual-layer two-flash backlight engineered to stay legible against both dark and light wallpapers.

<p align="center">
  <img src="docs/assets/liquid-banner.png" width="760" alt="Meniscus viscous liquid ripple and micro-beads notification banner" />
</p>

### Three Switchable Themes (Extensible `IslandTheme` Engine)

Switch instantaneously via the menu bar or the top-right `◐` toggle in the expanded panel. Every surface, rim, card, badge, and icon adapts declaratively through `ThemeRegistry` — including automatic print-contrast accent adaptation on light surfaces.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/theme-obsidian.png" alt="Obsidian Liquid Theme" /><br />
      <strong>Obsidian Liquid</strong><br />
      <sub>Cold obsidian glass · liquid ripples &amp; radial NoticeGlow</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/theme-swiss.png" alt="Swiss Flat Dark Theme" /><br />
      <strong>Swiss Flat Dark</strong><br />
      <sub>Matte charcoal · 1px hairlines &amp; 2D vector glyphs</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/theme-paper.png" alt="Paper Minimal Light Theme" /><br />
      <strong>Paper Minimal</strong><br />
      <sub>Warm gallery paper · ink typography &amp; high-contrast badges</sub>
    </td>
  </tr>
</table>

### Live Synced Lyrics & Now Playing Mini-Player

When there are no unread notifications and audio is playing (NetEase Cloud Music web/desktop, Bilibili, Apple Music, Spotify, YouTube — anything connected to macOS Now Playing), the idle bar transforms into a **flowing pixel wave + centered synced LRC lyric ticker + micro progress filament + clickable `⏮ ⏯ ⏭` controls** without stealing window focus.

<p align="center">
  <img src="docs/assets/music-bar-duo.png" width="760" alt="Collapsed live lyric bar in Obsidian Liquid and Paper Minimal themes" />
</p>

Hover or expand to reveal the widescreen **Now Playing Stage** alongside your notification feed — complete with album artwork, current & upcoming synced lyric lines, click-to-seek progress bar, and one-click jump back to your player.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/music-stage-obsidian.png" alt="Now Playing Stage — Obsidian Liquid" /><br />
      <sub>Expanded Now Playing · Obsidian Liquid</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/music-stage-paper.png" alt="Now Playing Stage — Paper Minimal" /><br />
      <sub>Expanded Now Playing · Paper Minimal</sub>
    </td>
  </tr>
</table>

## Integrations

| Source | Integration Mechanism | Permissions / Deps | Intrusive? |
| :--- | :--- | :--- | :--- |
| **T3 Code** | Read-only SQLite watcher on `~/.t3/userdata/statev2.sqlite` | None | Zero (read-only) |
| **Codex** | One-click `~/.codex/hooks.json` manager + `meniscus-notify hook codex` | None | Safe merge + backup |
| **Antigravity (`agy`)** | One-click `~/.gemini/config/hooks.json` named hook + auto T3 deduplication | None | Safe merge + backup |
| **WeChat** *(Feishu ready)* | NotificationCenter banner extraction + Menu Bar / Dock dual-badge fallback | Accessibility | Zero memory/file touch |
| **Music & Synced Lyrics** | `media-control stream` (macOS 15.4+ / 26 compatible) + NetEase / LRCLIB dual LRC lookup | `brew install media-control` | Zero login / zero cookies |
| **Any Script / Tool** | Local Unix Domain Socket (`/tmp/meniscus-<uid>.sock`) & `meniscus-notify` CLI | None | Local owner-only `0600` |

### Additional Polish
- **Full-Screen Auto-Hide**: Smoothly hides during full-screen video or presentations; briefly peeks when urgent notices arrive and retreats cleanly.
- **4-State App Restoration**: Clicking a notice or **Open App** reliably restores occluded, hidden (`Cmd+H`), Dock-minimized, and red-button-closed macOS apps.
- **Zero-Focus Hover & Local Hit-Testing**: Collapsed bar stays click-through for menu bar items while selectively enabling clicks on the `⏮ ⏯ ⏭` mini-controls.

## Quick Start

Requires **macOS 14+** and Apple Command Line Tools (**Swift 6.0+**, full Xcode is not required).

```bash
# 1. Run all 36 core math, store, theme & LRC self-tests
swift run meniscus-selftest

# 2. Build & bundle build/Meniscus.app (auto-bundles icons & AppIcon.icns)
./scripts/build-app.sh release

# 3. Launch Meniscus
open build/Meniscus.app

# Optional: enable system-wide Now Playing & live synced lyrics on macOS 15.4+ / 26
brew install media-control
```

### CLI & Automation (`meniscus-notify`)

```bash
# Send a custom notification
./build/Meniscus.app/Contents/MacOS/meniscus-notify send \
  --source "T3 Code" --source-id "t3" \
  --title "Build Succeeded" \
  --body "All 36 core checks passed in 0.8s." \
  --level flash --category success --color "#D4D4D8" \
  --bundle-id "com.t3tools.t3code"

# Remote-control Meniscus from Raycast, Hammerspoon, or shortcuts
./build/Meniscus.app/Contents/MacOS/meniscus-notify ctl toggle
./build/Meniscus.app/Contents/MacOS/meniscus-notify ctl theme paper-minimal
./build/Meniscus.app/Contents/MacOS/meniscus-notify ctl focus music
```

<details>
<summary><strong>Project Architecture</strong></summary>

```text
Sources/
├── MeniscusCore/                       # Zero-UI core library (independently testable)
│   ├── MotionCurves.swift              # Bounce / Drawer / Follow / MoveTurn physics
│   ├── IslandLiquid.swift              # Contour sampling, symmetric ripples, beads & metaballs
│   ├── NoticeModel.swift               # Unified notice payload, source defaults & paths
│   ├── NoticeStore.swift               # Thread merging, burst rate-limiting & filtering
│   ├── ThemeModel.swift                # Open IslandThemeID & theme catalog
│   └── LyricsModel.swift               # LRC parser, timeline binary search & playback estimator
├── Meniscus/                           # Native macOS AppKit + SwiftUI app
│   ├── App/MeniscusApp.swift           # Menu bar entry, watchedSources & CLI control router
│   ├── Theme/IslandTheme.swift         # Declarative tokens + Obsidian / Swiss / Paper registry
│   ├── State/                          # IslandController state machine & DemoNoticeFactory
│   ├── Services/                       # AppActivator (4-state), NowPlayingService, LyricsService
│   ├── Sources/                        # T3Code, Codex, Antigravity, MacApp & SocketBridge
│   ├── UI/                             # NotchPanel, LiquidIslandCanvas, IslandRootView,
│   │                                   # HistoryPanelView, NowPlayingStageView, LyricTickerView,
│   │                                   # PixelSpriteView, SourceIconView, FullScreenMonitor
│   └── Resources/Icons/                # Unified obsidian-glass icon pack
└── MeniscusCLI/main.swift              # meniscus-notify (send / ctl / hook codex / hook agy)
Tests/MeniscusCoreTests/                # Zero-dependency 36-check self-test runner
scripts/build-app.sh                    # Release bundler, AppIcon.icns generator & codesigner
```

</details>

<details>
<summary><strong>Permissions, Stable Signing & Diagnostics</strong></summary>

- **Accessibility Permission** (for WeChat watcher & restoring minimized windows): Grant access to `Meniscus.app` in *System Settings → Privacy & Security → Accessibility*.
- **Preserve Permissions Across Rebuilds (Optional)**: If you create a local self-signed code-signing certificate named `Meniscus Dev` in your login keychain, `./scripts/build-app.sh` detects and signs with it automatically so macOS preserves Accessibility TCC across rebuilds; otherwise it falls back to ad-hoc signing.
- **Diagnostic Logging**: Disabled by default. Enable `/tmp/meniscus-diag.log` for AX troubleshooting via `MENISCUS_DEBUG_DIAG=1` or `defaults write dev.meniscus.app meniscus.debugDiagLog -bool true`.

</details>

## Credits & Inspiration

- Motion curves, viscous liquid boundary math, and `NoticeGlow` aesthetics inspired by [MoFeng2223/BrimDeck](https://github.com/MoFeng2223/BrimDeck).
- macOS top-edge non-activating `NSPanel` shell inspired by [farouqaldori/vibe-notch](https://github.com/farouqaldori/vibe-notch).
- System-wide Now Playing bridge on macOS 15.4+ powered by [ungive/media-control](https://github.com/ungive/media-control).

## License

Released under the [MIT License](./LICENSE).
