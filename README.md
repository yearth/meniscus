# Meniscus

> 贴在 macOS 屏幕顶边的液态通知灵动岛（弯液面 / Meniscus）。

Meniscus 是一个原生 macOS 顶边通知灵动岛应用（Swift + SwiftUI + AppKit，无需 Xcode，仅 Swift Command Line Tools 即可构建），专为同时监控 AI 编程助手（**T3 Code**、**Codex**、**Antigravity / agy**）与即时通讯（**微信**等）而设计。

## 特性亮点

- **原生顶边壳层（物理刘海 & 外接屏双适配）**
  - 参考 [vibe-notch](https://github.com/farouqaldori/vibe-notch) 的无边框 `NSPanel` 方案，自动贴合 MacBook 物理刘海，或在无刘海外接屏上自适应菜单栏高度（支持「常规刘海 / 极细指示条 / 自动隐藏」三种闲置形态）。
  - **全屏自动隐藏**：看全屏视频或演示时平滑隐身，有新消息时短暂弹出提醒后自动退场。
  - **四态应用恢复**：点击通知或「打开应用」时，统一处理窗口被遮挡、`Cmd+H` 隐藏、最小化到程序坞（黄灯）以及仅关闭主窗口（红灯）四种状态。
- **液态动效与双栏光晕舞台**
  - 复刻 [BrimDeck](https://github.com/MoFeng2223/BrimDeck) 的核心动效数学模型：`Bounce`（0.32% 微过冲展开）、`Drawer`（0.75× 无过冲收起）、`MoveTurn` 中途折返、`IslandLiquid` 对称高斯轮廓波纹 + Metaball 液滴颈部、暗晕垫底与 0.75s 两闪背光。
  - 展开态采用扁宽双栏布局：左侧 `NoticeGlow` 径向光晕焦点舞台（完整正文 + 删除 / 复制 / 打开应用），右侧无框通知流，搭配 3 款低帧率像素伴侣动画与统一黑曜玻璃风图标包。
- **开箱即用的多源监听 + 可扩展总线**
  - **T3 Code**：只读监听 `~/.t3/userdata/statev2.sqlite`，实时推送任务完成、异常失败、命令/文件修改审批及追问提醒（黑曜金属风主题）。
  - **Codex**：通过菜单栏一键安装/卸载 `~/.codex/hooks.json` 钩子（首次写入自动备份原配置），经 `meniscus-notify hook codex` 推送完成与审批通知。
  - **Antigravity (`agy`)**：通过菜单栏一键安装/卸载 `~/.gemini/config/hooks.json` 命名钩子，经 `meniscus-notify hook agy` 推送任务完成、异常与追问提醒，并自动去重 T3 Code 内嵌实例。
  - **微信（以及后续飞书等）**：基于可复用的 `MacAppNoticeSource`（辅助功能通知横幅提取 + 菜单栏/Dock 双角标回退），不读取或修改目标应用内存与本地数据。
  - **本地 Socket / CLI**：任意脚本或工具均可通过 Unix Domain Socket（`/tmp/meniscus-<uid>.sock`）或 `meniscus-notify send` 接入。

## 快速构建与运行

环境要求：macOS 14+，已安装 Apple Command Line Tools（Swift 6.0+，无需完整 Xcode）。

```bash
# 1. 运行核心数学与存储自检（20 项）
swift run meniscus-selftest

# 2. 编译并打包 build/Meniscus.app（自动打包图标并生成 AppIcon.icns）
./scripts/build-app.sh release

# 3. 启动应用
open build/Meniscus.app
```

### 通过 CLI 推送通知

```bash
./build/Meniscus.app/Contents/MacOS/meniscus-notify send \
  --source "T3 Code" \
  --source-id "t3" \
  --title "构建与自检完成" \
  --body "全部 20 项核心检查已通过" \
  --level flash \
  --category success \
  --color "#D4D4D8" \
  --bundle-id "com.t3tools.t3code"
```

## 权限与签名说明

- **辅助功能权限（微信监听与最小化窗口恢复）**：在「系统设置 → 隐私与安全性 → 辅助功能」中授予 `Meniscus.app` 权限即可。
- **跨重编译保留权限（可选）**：如果在本地钥匙串中创建了一个名为 `Meniscus Dev` 的自签名代码签名证书，`./scripts/build-app.sh` 会自动检测并用它签名，避免每次重新编译后 macOS 重置辅助功能授权；未创建时脚本会自动回退为 ad-hoc 签名。
- **调试日志**：默认不落盘；如需排查辅助功能读取情况，可设置环境变量 `MENISCUS_DEBUG_DIAG=1` 或 `defaults write dev.meniscus.app meniscus.debugDiagLog -bool true` 开启 `/tmp/meniscus-diag.log`。

## 目录结构

```text
Sources/
├── MeniscusCore/                  # 零 UI 依赖的核心层（可独立单测）
│   ├── MotionCurves.swift         # Bounce / Drawer / Follow / MoveTurn 运动曲线
│   ├── IslandLiquid.swift         # 轮廓采样、对称波纹、拖尾液滴与 Metaball 颈部
│   ├── NoticeModel.swift          # 统一通知模型与默认配色/符号映射
│   └── NoticeStore.swift          # 通知合并、限流与筛选引擎
├── Meniscus/                      # macOS 原生应用
│   ├── App/MeniscusApp.swift      # 菜单栏入口与 watchedSources 生命周期托管
│   ├── State/                     # IslandController 状态机与 DemoNoticeFactory
│   ├── Services/AppActivator.swift# 4 态窗口恢复与剪贴板服务
│   ├── Sources/                   # NoticeSource 协议、T3Code / Codex / Antigravity / MacApp / SocketBridge
│   ├── UI/                        # NotchPanel、LiquidIslandCanvas、IslandRootView、HistoryPanelView 等
│   └── Resources/Icons/           # 统一黑曜玻璃风图标包
└── MeniscusCLI/main.swift         # meniscus-notify 命令行客户端
Tests/MeniscusCoreTests/           # 零依赖核心自检套件（meniscus-selftest）
scripts/build-app.sh               # Release 打包、生成 icns 与签名脚本
```

## 致谢与灵感

- 动效曲线与液态轮廓灵感来自 [MoFeng2223/BrimDeck](https://github.com/MoFeng2223/BrimDeck)
- macOS 顶边 `NSPanel` 壳层方案参考了 [farouqaldori/vibe-notch](https://github.com/farouqaldori/vibe-notch)

## License

[MIT](./LICENSE)
