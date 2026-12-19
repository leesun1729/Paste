# Paste — macOS 剪切板管理器

<p align="center">
  <img src="desktop-native/Sources/Paste/Resources/AppIcon.png" width="128" alt="Paste logo">
</p>

原生 macOS 菜单栏剪切板工具，使用 SwiftUI + AppKit 从零重建，支持 macOS 26+ 的 Liquid Glass 玻璃质感。自动记录复制历史，全局快捷键呼出面板，选中即粘贴。

纯本地运行，不需要 Node.js、前端服务或后端。

## 功能

- **自动捕获** — 文字 / 代码 / 链接 / 邮箱 / 电话 / JSON / 颜色 / Markdown / HTML / 图片 / 文件
- **智能类型识别** — 自动分类并显示对应图标与颜色，搜索关键词高亮
- **Liquid Glass 玻璃态** — 主面板、快速粘贴弹窗、卡片、按钮均透出并模糊背后内容（macOS 26+；旧系统回退为 NSVisualEffectView 毛玻璃）
- **全局呼出** — 任意 App 中 `⌘⇧V` 弹出快速粘贴面板（快捷键可在设置中录制修改）
- **弹窗键盘操作** — 直接输入搜索，`↑↓` 选择，`Enter` 粘贴，`⌥Enter` 仅复制，`⌘P` 置顶，`Esc` 关闭
- **主面板** — 侧边栏筛选（全部/收藏/置顶/各类型）、搜索、列表/网格视图、排序（最新/最早/最常用）、详情面板、双击复制
- **右键菜单** — 复制、粘贴、置顶、收藏、打开链接、写邮件、在访达中显示、删除
- **粘贴模式** — 自动粘贴（CGEvent `⌘V`，需要辅助功能授权）或仅写回剪贴板；自动切回上一个前台 App
- **收藏 & 置顶** — 常用内容固定在顶部；记录使用次数
- **隐私保护** — 过滤密码管理器等标记为敏感/临时的剪贴板内容（可开关）；可暂停监听
- **本地存储** — `~/Library/Application Support/Paste/` JSON + 图片文件，去重（SHA-256），
  可设置 7/14/30/90 天或永久保留，最多 50–5000 条（500/1000/2000/5000 快捷选项）
- **数据管理** — 导出/导入 JSON 备份（含图片）、清空全部数据、自动清理孤儿图片
- **外观 & 语言** — 跟随系统 / 浅色 / 深色；跟随系统 / English / 中文
- **其它** — 撤销删除提示、来源应用图标、开机自启（SMAppService）、音效、在鼠标附近打开弹窗、
  旧版数据自动迁移（UserDefaults 旧记录 + base64 图片）

## 系统要求

- macOS 14+（Liquid Glass 效果需要 macOS 26+）
- Xcode Command Line Tools（`xcode-select --install`）

## 构建与安装

```bash
# 1. 克隆
git clone https://github.com/leesun1729/Paste.git
cd Paste

# 2. 打包（生成 Paste.app 与 Paste.dmg）
bash package.sh

# 3. 安装
open Paste.dmg   # 将 Paste 拖入 Applications
```

`package.sh` 会自动使用 `MacOSX26.5.sdk` 编译（较新的 macOS 27 SDK 随附的 Command Line Tools
缺少 SwiftUI 宏插件，直接 `swift build` 会报 `SwiftUIMacros.StateMacro ... could not be found`）。
手动编译命令：

```bash
cd desktop-native
swift build -c release --sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
```

### 重新生成图标

App 图标（`AppIcon.icns` / `AppIcon.png`）、菜单栏模板图标（`StatusBarIcon.png`）、应用内 BrandMark
与 DMG 卷图标共用同一套矢量几何和配色，定义在
`desktop-native/Sources/Paste/DesignSystem/BrandMark.swift`。修改后重新生成资源：

```bash
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
swiftc -O -sdk "$SDK" -target arm64-apple-macos14.0 -o /tmp/paste-icon-gen \
  scripts/icon-generator/main.swift desktop-native/Sources/Paste/DesignSystem/BrandMark.swift
/tmp/paste-icon-gen desktop-native/Sources/Paste/Resources /tmp/Paste.iconset
iconutil -c icns /tmp/Paste.iconset -o desktop-native/Sources/Paste/Resources/AppIcon.icns
```

## 授权

自动粘贴需要 **辅助功能** 权限（用于模拟 `⌘V`）。其余功能（全局快捷键、记录、复制）无需授权。

打开 **系统设置 → 隐私与安全性 → 辅助功能**，勾选 Paste（或点 `+` 添加 `/Applications/Paste.app`）。
重新编译后如权限失效，删除列表中的旧 Paste 再重新添加。设置页的「权限」区域可直接查看状态并跳转。

## 使用

- 菜单栏左键点击图标 → 显示/隐藏主面板；右键 → 显示 Paste / 快速粘贴 / 暂停监听 / 设置 / 退出
- 任意 App 中 `⌘⇧V` 呼出快速粘贴面板
- 弹窗内直接输入即可搜索；`↑↓` 导航，`Enter` 粘贴到光标位置，`⌥Enter` 仅复制，`⌘P` 置顶，`Esc` 关闭
- 主面板中可搜索、切换列表/网格、排序、查看详情、置顶/收藏/删除

## 快捷键

| 快捷键 | 功能 |
|--------|------|
| `⌘⇧V`（可自定义） | 全局呼出/关闭快速粘贴面板 |
| `↑` `↓` | 弹窗 / 主面板列表导航 |
| `Enter` | 弹窗：粘贴并关闭；主面板：复制选中项 |
| `⌥Enter` | 弹窗：仅复制到剪贴板 |
| `⌘P` | 弹窗：置顶/取消置顶 |
| `Esc` | 关闭弹窗 / 设置页返回 / 清除搜索 / 隐藏主窗口 |
| `⌘F` | 主面板聚焦搜索框 |
| `⌘C` | 主面板复制选中项（非输入状态） |
| `Delete` | 主面板删除选中项（可撤销） |
| `⌘,` | 打开设置 |
| `⌘W` | 隐藏主窗口 |
| `⌘Q` | 退出应用 |

## 设置

主面板侧边栏底部点击 **设置**：

| 设置项 | 选项 |
|--------|------|
| 主题 | 跟随系统 / 浅色 / 深色 |
| 语言 | 跟随系统 / English / 中文 |
| 行为 | 自动粘贴、音效、在鼠标附近打开 |
| 快捷键 | 录制自定义全局快捷键 / 恢复默认 |
| 启动 | 开机自启 |
| 数据 | 保留 7/14/30/90 天或永久、最大条数、导出/导入备份、清空全部数据 |
| 隐私 | 忽略敏感内容、暂停监听 |
| 权限 | 辅助功能状态与授权入口 |
| 关于 | 版本、卸载 App、退出 |

## 技术栈

| 层 | 技术 |
|---|------|
| 语言 | Swift 6，Swift Package Manager |
| UI | SwiftUI + AppKit（无边框 NSPanel、NSHostingView） |
| 玻璃效果 | macOS 26+ Liquid Glass（SwiftUI `.glassEffect` / `NSGlassEffectView`），旧系统 NSVisualEffectView 回退 |
| 全局快捷键 | Carbon `RegisterEventHotKey`（无需辅助功能权限） |
| 剪贴板 | NSPasteboard 每 0.4s 轮询（文字 / 图片 / 文件，过滤隐藏类型） |
| 自动粘贴 | CGEvent 模拟 `⌘V`（需要辅助功能权限） |
| 存储 | 本地 JSON + 图片文件（Application Support） |
| 开机自启 | SMAppService |

## 项目结构

```
Paste/
├── package.sh                         构建 Paste.app 与 Paste.dmg（自动处理 SDK、DMG 卷图标）
├── scripts/icon-generator/            从 BrandMark.swift 生成 AppIcon / StatusBarIcon 的脚本
├── desktop-native/
│   ├── Package.swift
│   ├── Sources/Paste/
│   │   ├── main.swift                 入口
│   │   ├── App/                       AppDelegate、AppSettings、Panels（主/弹窗 NSPanel）、Localization
│   │   ├── Models/                    ClipboardItem（类型、哈希、过滤匹配）
│   │   ├── Services/                  ClipboardMonitor、ClipboardStore、PasteService、HotkeyManager、
│   │   │                              ContentDetector、ImageStore、SystemServices、ToastCenter、AppActions
│   │   ├── DesignSystem/              BrandMark.swift（logo 单一来源）、Glass.swift（Liquid Glass、卡片、按钮等组件）
│   │   ├── Views/Main/                MainView、Sidebar、Header、ClipboardListView（列表/网格）、DetailPane
│   │   ├── Views/Popup/               PopupView（快速粘贴面板）
│   │   ├── Views/Settings/            SettingsView（设置页）
│   │   ├── Views/Common/              ToastOverlay
│   │   └── Resources/                 AppIcon.icns、AppIcon.png、StatusBarIcon.png
│   └── LegacySourcesBackup/           旧版（WebView 版）Swift 源码备份，不参与编译
├── frontend/                          旧版 Next.js 前端（已不再使用）
├── backend/                           旧版 Express 云同步服务（已不再使用）
└── README.md
```

数据位置：`~/Library/Application Support/Paste/items.json` 与 `Images/`。

## 常见问题

| 问题 | 解决 |
|------|------|
| 粘贴后没有自动输入 | 在系统设置中为 Paste 授予辅助功能权限；未授权时仅复制到剪贴板并提示 |
| 全局快捷键无效 | 检查是否被其它 App 占用；在设置 → 快捷键中重新录制 |
| 玻璃效果变成普通毛玻璃 | Liquid Glass 需要 macOS 26 及以上 |
| 主窗口不见了/跑到别的屏幕 | 菜单栏左键图标或重新打开 App；删除窗口位置记录：`defaults delete com.paste.clipboard "NSWindow Frame PasteMainWindow"` |
| 旧版数据 | 首次启动自动从旧版 UserDefaults 迁移记录和图片，旧键随后移除 |
| 卸载 | 设置 → 关于 → 卸载 App（同时清除偏好与数据），或手动删除 App 与 `~/Library/Application Support/Paste` |

## License

MIT
