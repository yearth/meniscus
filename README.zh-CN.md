<div align="center">

<img src="docs/assets/logo.png" width="96" alt="Meniscus Logo" />

# Meniscus

**贴在 macOS 屏幕顶边的液态通知灵动岛与实时歌词迷你播放器。**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/yearth/meniscus)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![Zero Xcode](https://img.shields.io/badge/构建-无需%20Xcode-10B981?style=flat-square)](#快速构建与运行)
[![License: MIT](https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square)](./LICENSE)

[English](./README.md) · **简体中文**

<br />

<img src="docs/assets/hero-demo.gif" width="760" alt="Meniscus 实机演示：液态波纹通知、双栏展开舞台、实时切换主题与音乐播放器" />

</div>

---

**Meniscus**（弯液面）是一款原生 Swift + SwiftUI + AppKit 打造的 macOS 顶边通知灵动岛（仅需 Command Line Tools 即可构建，无需安装 Xcode），原生兼容 MacBook 物理刘海与无刘海外接屏。它将 **AI 编程助手（T3 Code、Codex、Antigravity / `agy`）**、**微信** 与 **全局实时同步歌词播放器** 收纳进同一块克制而灵动的顶边区域。

## 核心亮点

### 液态动效物理与即时通知

完整复刻 [BrimDeck](https://github.com/MoFeng2223/BrimDeck) 的动效数学模型——`Bounce`（0.32% 微过冲展开）、`Drawer`（0.75× 无过冲利落收起）、`MoveTurn` 中途折返、对称高斯边界波纹、拖尾微液滴，以及暗晕垫底的 0.75s 双层两闪背光（在浅色与深色壁纸上均保持清晰通透）。

<p align="center">
  <img src="docs/assets/liquid-banner.png" width="760" alt="Meniscus 液态波纹与微液滴横幅通知" />
</p>

### 三套可切换主题（声明式可扩展 `IslandTheme` 引擎）

支持通过菜单栏或展开面板右上角 `◐` 按钮一键实时切换。表面材质、描边、卡片、按钮、图标风格与浅色印刷对比度全部通过 `ThemeRegistry` 声明式驱动，扩展新主题无需修改布局代码。

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/theme-obsidian.png" alt="黑曜液态主题" /><br />
      <strong>黑曜液态</strong><br />
      <sub>冷感黑曜玻璃 · 液态波纹与径向 NoticeGlow 光晕</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/theme-swiss.png" alt="深炭极简主题" /><br />
      <strong>深炭极简</strong><br />
      <sub>哑光深炭纯平 · 1px 细线与 2D 矢量徽标</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/theme-paper.png" alt="素纸极简主题" /><br />
      <strong>素纸极简</strong><br />
      <sub>温润画廊纸感 · 墨色排版与浅底高对比徽标</sub>
    </td>
  </tr>
</table>

### 闲置态实时歌词弹幕与迷你播放器

当没有未读通知且本机正在播放音频时（网易云网页版/客户端、B 站、Apple Music、Spotify、YouTube 等任意接入系统 Now Playing 的音源），收起态自动变为 **流动水波像素动画 + 居中实时 LRC 歌词弹幕（长句自动羽化滚屏）+ 底部极细进度丝 + 局部可点 `⏮ ⏯ ⏭` 控制条**，不抢窗口焦点、不遮挡菜单栏点击。

<p align="center">
  <img src="docs/assets/music-bar-duo.png" width="760" alt="黑曜液态与素纸极简双主题下的收起态实时歌词条" />
</p>

悬停或点击展开即可在扁宽双栏中切换 **Now Playing 焦点舞台**（专辑封面、当前与下一句同步歌词、点击跳转进度条、一键唤起播放器），右侧保留实时通知流；一旦有新消息到达，通知始终优先弹出。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/music-stage-obsidian.png" alt="展开态播放器舞台 — 黑曜液态" /><br />
      <sub>展开态正在播放 · 黑曜液态</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/music-stage-paper.png" alt="展开态播放器舞台 — 素纸极简" /><br />
      <sub>展开态正在播放 · 素纸极简</sub>
    </td>
  </tr>
</table>

## 接入能力一览

| 来源 | 接入机制 | 权限 / 依赖 | 侵入性 |
| :--- | :--- | :--- | :--- |
| **T3 Code** | 只读监听 `~/.t3/userdata/statev2.sqlite` | 无 | 零侵入（只读） |
| **Codex** | 菜单栏一键管理 `~/.codex/hooks.json` + `meniscus-notify hook codex` | 无 | 安全合并 + 自动备份 |
| **Antigravity (`agy`)** | 菜单栏一键管理 `~/.gemini/config/hooks.json` 命名钩子 + 自动去重 T3 内嵌实例 | 无 | 安全合并 + 自动备份 |
| **微信** *(已预留飞书)* | 辅助功能提取系统通知横幅 + 菜单栏/Dock 双角标回退 | 辅助功能权限 | 不碰进程内存与本地文件 |
| **音乐与同步歌词** | `media-control stream`（兼容 macOS 15.4+ / 26）+ 网易云/LRCLIB 双引擎 LRC 歌词 | `brew install media-control` | 零登录、零 Cookie |
| **任意脚本 / 工具** | 本地 Unix Domain Socket（`/tmp/meniscus-<uid>.sock`）与 `meniscus-notify` CLI | 无 | 仅限当前用户 `0600` |

### 更多细节打磨
- **全屏自动隐藏**：看全屏视频或演示时平滑隐身，有新消息时短暂弹出后自动退场。
- **四态应用恢复**：点击通知或「打开应用」时，统一恢复被遮挡、`Cmd+H` 隐藏、最小化到 Dock（黄灯）以及仅关闭主窗口（红灯）四种状态。
- **局部穿透交互**：收起态对菜单栏保持点击穿透，仅在鼠标移至右侧 `⏮ ⏯ ⏭` 三键区域时精准激活点击，不误触展开。

## 快速构建与运行

环境要求：**macOS 14+**，已安装 Apple Command Line Tools（**Swift 6.0+**，无需完整 Xcode）。

```bash
# 1. 运行全部 36 项核心动效、存储、主题与 LRC 歌词自检
swift run meniscus-selftest

# 2. 编译并打包 build/Meniscus.app（自动打包图标并生成 AppIcon.icns）
./scripts/build-app.sh release

# 3. 启动应用
open build/Meniscus.app

# 可选：启用 macOS 15.4+ / 26 全局音乐与实时同步歌词
brew install media-control
```

### CLI 推送与快捷控制（`meniscus-notify`）

```bash
# 推送自定义通知
./build/Meniscus.app/Contents/MacOS/meniscus-notify send \
  --source "T3 Code" --source-id "t3" \
  --title "构建与自检完成" \
  --body "全部 36 项核心检查已通过" \
  --level flash --category success --color "#D4D4D8" \
  --bundle-id "com.t3tools.t3code"

# 配合 Raycast / Hammerspoon / 快捷键远程控制灵动岛
./build/Meniscus.app/Contents/MacOS/meniscus-notify ctl toggle
./build/Meniscus.app/Contents/MacOS/meniscus-notify ctl theme paper-minimal
./build/Meniscus.app/Contents/MacOS/meniscus-notify ctl focus music
```

<details>
<summary><strong>目录结构与模块设计</strong></summary>

```text
Sources/
├── MeniscusCore/                       # 零 UI 依赖的核心层（可独立单测）
│   ├── MotionCurves.swift              # Bounce / Drawer / Follow / MoveTurn 运动曲线
│   ├── IslandLiquid.swift              # 轮廓采样、对称波纹、拖尾液滴与 Metaball 颈部
│   ├── NoticeModel.swift               # 统一通知模型与默认配色/符号映射
│   ├── NoticeStore.swift               # 通知合并、限流与筛选引擎
│   ├── ThemeModel.swift                # 开放式 IslandThemeID 与主题目录
│   └── LyricsModel.swift               # LRC 歌词解析、二分匹配与播放进度估算
├── Meniscus/                           # macOS 原生应用
│   ├── App/MeniscusApp.swift           # 菜单栏入口、watchedSources 托管与 CLI 控制路由
│   ├── Theme/IslandTheme.swift         # 声明式 Token 与黑曜液态 / 深炭极简 / 素纸极简注册表
│   ├── State/                          # IslandController 状态机与 DemoNoticeFactory
│   ├── Services/                       # AppActivator（4 态恢复）、NowPlayingService、LyricsService
│   ├── Sources/                        # T3Code / Codex / Antigravity / MacApp / SocketBridge
│   ├── UI/                             # NotchPanel、LiquidIslandCanvas、IslandRootView、
│   │                                   # HistoryPanelView、NowPlayingStageView、LyricTickerView 等
│   └── Resources/Icons/                # 统一黑曜玻璃风图标包
└── MeniscusCLI/main.swift              # meniscus-notify（send / ctl / hook codex / hook agy）
Tests/MeniscusCoreTests/                # 零依赖 36 项核心自检套件
scripts/build-app.sh                    # Release 打包、生成 icns 与签名脚本
```

</details>

<details>
<summary><strong>权限、跨重编译固定签名与调试日志</strong></summary>

- **辅助功能权限（微信监听与最小化窗口恢复）**：在「系统设置 → 隐私与安全性 → 辅助功能」授予 `Meniscus.app` 权限即可。
- **跨重编译保留权限（可选）**：在登录钥匙串创建名为 `Meniscus Dev` 的自签名代码签名证书后，`./scripts/build-app.sh` 会自动检测并用其签名，避免每次重编译后 macOS 重置辅助功能授权；未创建时自动回退 ad-hoc 签名。
- **调试日志**：默认不落盘；排查辅助功能读取情况时可设置环境变量 `MENISCUS_DEBUG_DIAG=1` 或执行 `defaults write dev.meniscus.app meniscus.debugDiagLog -bool true` 开启 `/tmp/meniscus-diag.log`。

</details>

## 致谢与灵感

- 动效曲线、液态轮廓算法与 `NoticeGlow` 视觉灵感来自 [MoFeng2223/BrimDeck](https://github.com/MoFeng2223/BrimDeck)
- macOS 顶边无焦点 `NSPanel` 壳层参考了 [farouqaldori/vibe-notch](https://github.com/farouqaldori/vibe-notch)
- macOS 15.4+ 全局 Now Playing 桥接基于 [ungive/media-control](https://github.com/ungive/media-control)

## License

基于 [MIT License](./LICENSE) 开源。
