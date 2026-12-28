# myleaf

**English** | [简体中文](README-zh.md)

> A fast, lightweight native macOS LaTeX editor and PDF reading workspace for academic writing.

[Releases](https://github.com/65zlui/Myleaf/releases) · [Debugging Notes](DEBUGGING.md)

![version](https://img.shields.io/badge/version-v0.3.6-brightgreen)
![macOS](https://img.shields.io/badge/platform-macOS_14+-blue)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/license-MIT-green)

---

## Highlights

- **Fast offline-first compilation** — Uses Tectonic (`--only-cached`) with persistent per-document build caches (`--keep-intermediates`) and automatic online fallback, plus `pdflatex` fallback. Process completion uses `terminationHandler` + `DispatchSemaphore` (no polling delay), logs go to files (no pipe deadlocks), and runs time out cleanly after 5 minutes.
- **Native LaTeX editor** — `NSTextView`-backed with debounced viewport syntax highlighting wrapped in `autoreleasepool`, dynamic light/dark mode support, UTF-16 safe slicing, capped 100-level undo history isolated per tab, smart plain-text paste, and native find/replace (`⌘F`).
- **Live PDF preview & reader** — `PDFKit` file-backed preview cached in `~/Library/Caches/myleaf/pdfs` with reference-counted pinning so active tabs are never evicted under memory pressure. Open any standalone PDF (`⌘⇧O`) without a `.tex` file, search with multi-match highlighting (`⌘⇧F`), and release decoded page tiles cleanly on tab close/switch.
- **Hover translation & literature assistant** — In standalone PDF reading mode, hover a sentence for 350 ms to get a Simplified Chinese translation and its role in context (BYOK DeepSeek API key stored in macOS Keychain). The Literature Assistant panel runs local `pi` CLI with `web_search` enabled via an injectable backend provider.
- **Multi-tab workspace** — Compact in-window tabs (`⌘T` / `⌘W` / `⇧⌘T` / `⌃Tab` / `⌘1`–`⌘9`). Reopening a closed tab restores both PDF reader state and the underlying `.tex` source, saved state, and return-to-welcome flag.
- **19 built-in templates (AES-256-GCM packed)** — Conference (8), Journal (3), and bilingual Chinese/English Thesis (8) templates packaged inside an encrypted `templates.mlpack` bundle (`MLTP` header + `CryptoKit` AES-256-GCM). Plaintext `.tex` sources are kept out of the repository and release bundles.
- **BibTeX & export** — Structured `.bib` parsing (supports `.`, `/`, `+` citation keys and preserves `%`-prefixed lines inside multiline fields), batch `\cite{key}` insertion, PDF export (`⌘E`), and Pandoc DOCX export (`⌘⇧E`) with in-app Pandoc/Tectonic installers.
- **Memory jitter monitoring & diagnostics** — Samples `task_info(TASK_VM_INFO)` every 2 s, computes sliding-window jitter and leak-drift indicators (`Last Δ`, `1m Range`, `Avg Jitter`, `Spikes`, `Stable` / `Jitter` / `Leak Risk`), writes 1-minute JSONL logs (7-day retention), and records build phase timings and launch marks.
- **Cross-platform-ready core boundaries** — Direct `AppKit` / macOS calls in services, view models, and SwiftUI views are abstracted behind `FileDialogServicing`, `ClipboardServicing`, `FileOpeningServicing`, `KeyValueStoring`, `SecretStoring`, `AppPaths`, pure-Foundation `LaTeXTokenizer`, `PlatformColors`, and `PlatformSplitView`.

---

## Screenshots

| Template Picker | Settings |
| :---: | :---: |
| ![Template Picker](screenshots/template-picker.png) | ![Settings](screenshots/settings.png) |

---

## Installation

### Requirements

- macOS 14.0 (Sonoma) or later
- Apple Silicon (`arm64`) or Intel (`x86_64`)

### Homebrew Cask (Recommended)

```bash
brew tap 65zlui/myleaf https://github.com/65zlui/Myleaf
brew trust 65zlui/myleaf        # Homebrew 7+ only; skip on older versions
brew install --cask myleaf
```

The cask downloads the release DMG and strips its quarantine attribute so the ad-hoc-signed app opens without a Gatekeeper prompt.

- **Upgrade** (preserves all caches, tools, and preferences): `brew upgrade --cask myleaf`
- **Uninstall** (keeps user data): `brew uninstall --cask myleaf`
- **Full uninstall** (removes user data & caches): `brew uninstall --zap --cask myleaf`

> If GitHub is slow or blocked, tap via SSH (`git@github.com:65zlui/Myleaf.git`) or configure `HTTPS_PROXY` / `ALL_PROXY`.

### Release Packages

Download from [Releases](https://github.com/65zlui/Myleaf/releases):

| Mode | Package | Effect |
| --- | --- | --- |
| **Full install / upgrade** | `myleaf-0.3.6.pkg` (or DMG/ZIP) | Installs `/Applications/myleaf.app`; upgrades preserve all user data and caches |
| **Uninstall (keep data)** | `myleaf-uninstaller-keepdata-0.3.6.pkg` | Removes only `/Applications/myleaf.app` |
| **Full uninstall** | `myleaf-uninstaller-0.3.6.pkg` | Removes the app **and** all per-user data, tools, logs, and caches |

> Release builds are ad-hoc signed (Hardened Runtime, no paid Developer ID). If macOS blocks a manual DMG/PKG install, right-click and choose **Open**.

### Data & Cache Paths

| What | Path | Preserved on upgrade |
| --- | --- | :---: |
| Application | `/Applications/myleaf.app` | Replaced |
| Managed tools (Tectonic / Pandoc) | `~/Library/Application Support/myleaf` | Yes |
| Tectonic package cache | `~/Library/Caches/Tectonic`, `~/.cache/Tectonic` | Yes |
| Incremental build cache | `~/Library/Caches/myleaf/builds` | Yes |
| PDF preview cache (max 3 unpinned) | `~/Library/Caches/myleaf/pdfs` | Yes |
| Build, memory & launch logs | `~/Library/Logs/myleaf` | Yes |
| Preferences & recent projects | `~/Library/Preferences/com.65zlui.myleaf.plist` | Yes |
| Assistant API key | macOS Keychain (`com.65zlui.myleaf`) | Yes |

Your `.tex` project files and system TeX/Pandoc installations are never removed.

---

## Keyboard Shortcuts

| Action | Shortcut | Action | Shortcut |
| --- | --- | --- | --- |
| New Tab | `⌘T` | Compile | `⌘B` |
| New Document | `⌘N` | Build Log | `⌘⇧L` |
| New from Template | `⌘⇧N` | Find in Editor | `⌘F` |
| Open `.tex` | `⌘O` | Find in PDF | `⌘⇧F` |
| Open PDF (Reader) | `⌘⇧O` | Export PDF | `⌘E` |
| Save / Save As | `⌘S` / `⌘⇧S` | Export Word | `⌘⇧E` |
| Close / Reopen Tab | `⌘W` / `⌘⇧T` | Next / Prev Tab | `⌃Tab` / `⌃⇧Tab` |
| Select Tab 1–8 / Last | `⌘1`–`⌘8` / `⌘9` | Settings | `⌘,` |

---

## Project Structure

```text
myleaf/
├── myleaf/
│   ├── ContentView.swift
│   ├── myleafApp.swift
│   ├── Models/                  # LaTeXDocument, Template, BibTeXEntry, CompilationRecord
│   ├── ViewModels/              # WorkspaceModel, EditorViewModel
│   ├── Views/                   # SwiftUI views, PlatformColors, PlatformSplitView, adapters
│   ├── Services/                # LaTeXCompiler, ExportService, TemplateManager, ToolManager,
│   │   │                        # TectonicInstaller, UpdateChecker, ProjectHistoryManager,
│   │   │                        # BibTeXParser, FileDialogService
│   │   └── Assistant/           # AssistantBackend, AssistantSettings, DeepSeekAPIBackend,
│   │                            # PiCLIBackend, HoverLookupService, LiteratureAssistantModel
│   ├── Utils/                   # AppPaths, KeyValueStore, KeychainStore, PlatformServices,
│   │                            # LaTeXTokenizer, LaTeXSyntaxHighlighter, TemplatePackCrypto,
│   │                            # PDFCache, BuildLogStore, MemoryMonitor, LaunchMetrics,
│   │                            # InstallationChecker, AntiDebug
│   └── Resources/Templates/     # templates.mlpack (AES-256-GCM encrypted template bundle)
├── myleafTests/                 # Unit, compiler, decoupling, regression & memory tests
├── myleafUITests/               # UI tests
├── scripts/
│   ├── package-app.sh           # Universal build, ad-hoc sign, DMG / ZIP / PKG packaging
│   ├── pack-templates.swift     # Packs plaintext templates into templates.mlpack
│   └── pkg/                     # Installer & uninstaller scripts
├── Casks/myleaf.rb              # Homebrew Cask formula
└── .github/workflows/           # Automated v* tag GitHub Release workflow
```

---

## Development

### Build & Run

```bash
git clone https://github.com/65zlui/Myleaf.git
cd Myleaf
open myleaf.xcodeproj
```

### Run Tests

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -scheme myleafTests -configuration Debug \
  -destination 'platform=macOS,arch=arm64' test
```

The test suite covers templates (`templates.mlpack` decryption), BibTeX parsing, workspace/tab restoration, PDF search, decoupling abstractions, bug regressions, memory jitter/tail-log reading, update checking, and end-to-end LaTeX compilation.

### Repack Templates

Plaintext templates (`myleaf/Resources/Templates/templates.json` and `*/*.tex`) are gitignored locally. After editing local template files, regenerate the encrypted bundle:

```bash
swift scripts/pack-templates.swift
```

### Release Packaging

```bash
./scripts/package-app.sh
```

Builds a universal (`arm64` + `x86_64`) Hardened Runtime bundle and writes `myleaf-<version>.{dmg,zip,pkg}`, both uninstaller packages, and `SHA256SUMS.txt` under `dist/`. Pushing a `v*` tag triggers the same pipeline on GitHub Actions (`macos-15`) and publishes the GitHub Release.

---

## License

[MIT License](LICENSE) · Author: **Zhang Rui** ([65zlui](https://github.com/65zlui))
