# myleaf

[English](README.md) | **简体中文**

> 轻量、极速的原生 macOS LaTeX 编辑器与 PDF 阅读工作台。

[Releases](https://github.com/65zlui/Myleaf/releases) · [调试记录](DEBUGGING.md)

![version](https://img.shields.io/badge/version-v0.3.6-brightgreen)
![macOS](https://img.shields.io/badge/platform-macOS_14+-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/license-MIT-green)

---

## 核心特性

- **极速离线优先编译**：首选 Tectonic（默认 `--only-cached` 跳过冗余网络检查）并配合按文档隔离的持久化增量构建缓存（`--keep-intermediates`），缺少本地宏包时自动回退联网重试；无 Tectonic 时自动降级 `pdflatex`。子进程采用 `terminationHandler` + `DispatchSemaphore`（零轮询延迟）、日志写入文件（避免管道死锁）、5 分钟超时自动终止。
- **原生 LaTeX 编辑器**：基于 `NSTextView`，视口级防抖语法高亮（包裹 `autoreleasepool` 及时回收临时对象）、动态浅色/深色主题、UTF-16 安全字符边界切片、100 级撤销栈按标签隔离、纯文本智能粘贴、原生查找与替换（`⌘F`）。
- **实时 PDF 预览与独立阅读器**：`PDFKit` 文件级预览缓存于 `~/Library/Caches/myleaf/pdfs`，支持引用计数 Pin 保护（活跃标签在内存压力下不会被误删）。支持独立打开任意 PDF（`⌘⇧O`）、多匹配高亮搜索（`⌘⇧F`），并在切换/关闭标签时立即释放解码瓦片缓存。
- **悬停翻译与文献助手**：独立 PDF 阅读模式下悬停句子 350ms 即可查看简体中文翻译与上下文作用（自填 DeepSeek API Key，存入 macOS Keychain）；文献助手支持通过本机 `pi` CLI 的 `web_search` 检索文献（后端可注入抽象）。
- **多标签工作区**：窗口内紧凑标签栏（`⌘T` / `⌘W` / `⇧⌘T` / `⌃Tab` / `⌘1`–`⌘9`）。重新打开已关闭标签可同时恢复 PDF 阅读状态、底层未保存 `.tex` 源码与返回欢迎页标记。
- **19 套加密打包内置模板**：涵盖会议（8）、期刊（3）与中英双语学位论文（8），统一使用 AES-256-GCM 加密打包为单个 `templates.mlpack`（`MLTP` 文件头 + `CryptoKit`），仓库与发布包中不再包含明文 `.tex`。
- **BibTeX 与导出**：结构化解析 `.bib`（支持 `.` / `/` / `+` 引用键，保留多行字段内以 `%` 开头的正文）、批量插入 `\cite{key}`、导出 PDF（`⌘E`）与 Pandoc Word（`⌘⇧E`），内置 Tectonic / Pandoc 一键安装。
- **内存抖动监测与诊断**：每 2 秒通过 `task_info(TASK_VM_INFO)` 采样，在 `Settings → Performance` 实时展示 `Last Δ`、`1m Range`、`Avg Jitter`、`Spikes` 与 `Stable` / `Jitter` / `Leak Risk` 状态徽章，并记录 1 分钟粒度 JSONL 日志（保留 7 天）、编译阶段耗时与启动耗时。
- **面向跨端解耦的核心边界**：服务层、ViewModel 与 SwiftUI 视图中的 macOS / `AppKit` 依赖已抽象为 `FileDialogServicing`、`ClipboardServicing`、`FileOpeningServicing`、`KeyValueStoring`、`SecretStoring`、`AppPaths`、纯 `Foundation` 的 `LaTeXTokenizer`、`PlatformColors` 与 `PlatformSplitView`。

---

## 截图预览

| 模板选择 | 设置 |
| :---: | :---: |
| ![模板选择](screenshots/template-picker.png) | ![设置](screenshots/settings.png) |

---

## 安装

### 系统要求

- macOS 14.0 (Sonoma) 或更高版本
- Apple Silicon（`arm64`）或 Intel（`x86_64`）

### Homebrew Cask（推荐）

```bash
brew tap 65zlui/myleaf https://github.com/65zlui/Myleaf
brew trust 65zlui/myleaf        # 仅 Homebrew 7+ 需要；旧版可跳过
brew install --cask myleaf
```

Cask 使用与 GitHub Release 相同的 DMG，并在安装后自动清除 quarantine 标记，ad-hoc 签名的应用首次启动不会被 Gatekeeper 拦截。

- **升级**（完整保留全部缓存、工具与设置）：`brew upgrade --cask myleaf`
- **卸载（保留数据）**：`brew uninstall --cask myleaf`
- **完整卸载（清除全部用户数据与缓存）**：`brew uninstall --zap --cask myleaf`

> 若 GitHub 访问慢或被阻断，可改用 SSH tap（`git@github.com:65zlui/Myleaf.git`）或配置 `HTTPS_PROXY` / `ALL_PROXY`。

### Release 安装包

前往 [Releases](https://github.com/65zlui/Myleaf/releases) 下载：

| 方式 | 安装包 | 说明 |
| --- | --- | --- |
| **完整安装 / 升级** | `myleaf-0.3.6.pkg`（或 DMG / ZIP） | 安装到 `/Applications/myleaf.app`，升级完整保留缓存与用户数据 |
| **卸载（保留数据）** | `myleaf-uninstaller-keepdata-0.3.6.pkg` | 仅移除 `/Applications/myleaf.app` |
| **完整卸载** | `myleaf-uninstaller-0.3.6.pkg` | 移除应用**及全部**用户数据、工具、日志和缓存 |

> Release 构建采用 ad-hoc 签名（Hardened Runtime，无付费 Developer ID）。手动安装 DMG/PKG 若被 macOS 拦截，右键选择 **打开** 即可。

### 数据与缓存路径

| 内容 | 路径 | 升级是否保留 |
| --- | --- | :---: |
| 应用本体 | `/Applications/myleaf.app` | 替换 |
| 内置管理命令行工具（Tectonic / Pandoc） | `~/Library/Application Support/myleaf` | 是 |
| Tectonic 宏包缓存 | `~/Library/Caches/Tectonic`、`~/.cache/Tectonic` | 是 |
| 增量编译缓存 | `~/Library/Caches/myleaf/builds` | 是 |
| PDF 预览缓存（未 Pin 最多保留 3 份） | `~/Library/Caches/myleaf/pdfs` | 是 |
| 编译 / 内存 / 启动日志 | `~/Library/Logs/myleaf` | 是 |
| 偏好设置与最近项目 | `~/Library/Preferences/com.65zlui.myleaf.plist` | 是 |
| 助手 API Key | macOS Keychain（`com.65zlui.myleaf`） | 是 |

你的 `.tex` 项目文件以及系统级 TeX / Pandoc 安装在任何模式下都不会被删除。

---

## 常用快捷键

| 操作 | 快捷键 | 操作 | 快捷键 |
| --- | --- | --- | --- |
| 新建标签 | `⌘T` | 编译 | `⌘B` |
| 新建文档 | `⌘N` | 构建日志 | `⌘⇧L` |
| 从模板新建 | `⌘⇧N` | 编辑器查找 | `⌘F` |
| 打开 `.tex` | `⌘O` | PDF 查找 | `⌘⇧F` |
| 打开 PDF（阅读模式） | `⌘⇧O` | 导出 PDF | `⌘E` |
| 保存 / 另存为 | `⌘S` / `⌘⇧S` | 导出 Word | `⌘⇧E` |
| 关闭 / 恢复标签 | `⌘W` / `⌘⇧T` | 下一个 / 上一个标签 | `⌃Tab` / `⌃⇧Tab` |
| 切换标签 1–8 / 最后 | `⌘1`–`⌘8` / `⌘9` | 设置 | `⌘,` |

---

## 项目结构

```text
myleaf/
├── myleaf/
│   ├── ContentView.swift
│   ├── myleafApp.swift
│   ├── Models/                  # LaTeXDocument, Template, BibTeXEntry, CompilationRecord
│   ├── ViewModels/              # WorkspaceModel, EditorViewModel
│   ├── Views/                   # SwiftUI 视图、PlatformColors、PlatformSplitView 及适配器
│   ├── Services/                # LaTeXCompiler, ExportService, TemplateManager, ToolManager,
│   │   │                        # TectonicInstaller, UpdateChecker, ProjectHistoryManager,
│   │   │                        # BibTeXParser, FileDialogService
│   │   └── Assistant/           # AssistantBackend, AssistantSettings, DeepSeekAPIBackend,
│   │                            # PiCLIBackend, HoverLookupService, LiteratureAssistantModel
│   ├── Utils/                   # AppPaths, KeyValueStore, KeychainStore, PlatformServices,
│   │                            # LaTeXTokenizer, LaTeXSyntaxHighlighter, TemplatePackCrypto,
│   │                            # PDFCache, BuildLogStore, MemoryMonitor, LaunchMetrics,
│   │                            # InstallationChecker, AntiDebug
│   └── Resources/Templates/     # templates.mlpack（AES-256-GCM 加密模板包）
├── myleafTests/                 # 单元、编译、解耦、回归与内存测试
├── myleafUITests/               # UI 测试
├── scripts/
│   ├── package-app.sh           # 通用架构构建、签名、DMG / ZIP / PKG 打包
│   ├── pack-templates.swift     # 将本地明文模板打包加密为 templates.mlpack
│   └── pkg/                     # 安装与卸载脚本
├── Casks/myleaf.rb              # Homebrew Cask 配置
└── .github/workflows/           # 推送 v* tag 自动发布 GitHub Release
```

---

## 开发指南

### 编译与运行

```bash
git clone https://github.com/65zlui/Myleaf.git
cd Myleaf
open myleaf.xcodeproj
```

### 运行测试

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -scheme myleafTests -configuration Debug \
  -destination 'platform=macOS,arch=arm64' test
```

测试覆盖模板加密包解密、BibTeX 解析、标签恢复、PDF 搜索、解耦抽象、回归缺陷、内存抖动与日志尾部读取、更新检查以及端到端 LaTeX 编译。

### 重新打包加密模板

明文模板（`myleaf/Resources/Templates/templates.json` 与 `*/*.tex`）已加入 `.gitignore` 仅保存在本地。修改模板后执行：

```bash
swift scripts/pack-templates.swift
```

### 打包发布

```bash
./scripts/package-app.sh
```

脚本会构建通用架构（`arm64` + `x86_64`）Hardened Runtime 应用，并在 `dist/` 下生成 `myleaf-<version>.{dmg,zip,pkg}`、两个卸载包与 `SHA256SUMS.txt`。推送 `v*` tag 后，GitHub Actions（`macos-15`）会自动执行相同流程并发布 GitHub Release。

---

## 许可

[MIT License](LICENSE) · 作者：**Zhang Rui**（[65zlui](https://github.com/65zlui)）
