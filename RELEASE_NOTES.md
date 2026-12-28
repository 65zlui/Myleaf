# myleaf 0.3.6

**Memory footprint improvements and encrypted template packaging.**

## Highlights

### Memory optimizations
- Released PDFKit's decoded page tile cache immediately when switching or closing
  tabs (`pdfView.document = nil` in `dismantleNSView`), and asked the allocator
  to return freed heap pages (`malloc_zone_pressure_relief`) after closing PDF
  reader views or tabs.
- Wrapped syntax-highlighting passes in `autoreleasepool` and replaced the
  retained viewport snippet string with a lightweight hash/length pair.
- Updated `LaTeXCompiler.readLog` to read only the trailing 200 KB of build logs
  on valid UTF-8 boundaries, avoiding full-file allocations on verbose logs.
- Tightened the PDF hover explanation cache cap from 100 to 50 entries and
  released capacity when clearing.

### Template packaging
- Packed all 19 built-in LaTeX templates into a single AES-256-GCM encrypted
  `templates.mlpack` bundle (`TemplatePackCrypto`) loaded directly by
  `TemplateManager`.
- Added `scripts/pack-templates.swift` and stopped bundling plaintext `.tex`
  template files in the repository or release artifacts.

## Packages

- `myleaf-0.3.6.pkg` — installer (recommended)
- `myleaf-0.3.6.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.6.zip`
- `myleaf-uninstaller-0.3.6.pkg` / `myleaf-uninstaller-keepdata-0.3.6.pkg`

---

# myleaf 0.3.5

**Faster LaTeX compilation, memory jitter monitoring, bug fixes, and cross-platform decoupling.**

## Highlights

### Faster compilation
- Persistent per-document build cache directories (`--keep-intermediates`) preserve
  `.aux`, `.toc`, and `.bbl` intermediates across recompiles for saved files.
- Offline-first Tectonic pass (`--only-cached`) avoids unnecessary bundle/package
  network checks and automatically retries online if a resource is not yet cached.
- Replaced 50 ms process polling with `terminationHandler` + `DispatchSemaphore`
  for immediate completion wake-up.

### Memory jitter monitoring & leak/churn fixes
- Added sliding-window jitter and leak-drift metrics (`Last Δ`, `1m Range`,
  `Avg Jitter`, `Spikes`, and `Stable` / `Jitter` / `Leak Risk` status badge) in
  `Settings → Performance` and `OSLog` warnings for spikes/sustained drift.
- Fixed a self-retain cycle in `MemoryMonitor`'s pressure event handler and added
  `deinit` task cancellation in `PDFPreviewView` and `PDFSearchState`.
- Added reference-counted pinning in `PDFCache` so active tab PDFs are not
  evicted under memory pressure or multi-tab churn.
- Reduced editor scroll allocation churn by removing redundant `Task` wrappers on
  main-queue scroll notifications and caching the last highlighted viewport snippet.

### Bug fixes
- Isolated `LaTeXEditorView` / `PDFPreviewView` per tab and cleared undo history
  on document switches so `⌘Z` and PDF search highlights never leak across tabs.
- Restored underlying `.tex` source, saved state, and return-to-welcome flag when
  reopening a closed PDF reader tab (`⇧⌘T`).
- Kept the current document and surfaced an error message when opening an
  unreadable `.tex` file fails instead of returning to the Welcome screen.
- Updated `BibTeXParser` to accept `.`, `/`, and `+` in citation keys and to
  preserve `%`-prefixed lines inside multiline field values.
- Aligned long-paragraph syntax highlighting slices to composed character
  boundaries and switched body text color to dynamic `NSColor.textColor`.
- Avoided synchronous login-shell `which pandoc` checks during SwiftUI rendering
  and redirected unused probe `stderr` streams to `/dev/null`.
- Used unique temporary download filenames for Tectonic/Pandoc installers and
  added re-entrancy guard for Pandoc installation.
- Marked `AssistantSettings.apiKey` as loaded on direct writes so a subsequent
  lazy load does not overwrite it.

### Cross-platform decoupling
- Extracted `FileDialogServicing`, `ClipboardServicing`, `FileOpeningServicing`,
  `KeyValueStoring`, `SecretStoring`, `AppPaths`, pure-Foundation `LaTeXTokenizer`,
  `PlatformColors`, `PlatformSplitView`, and injectable `LiteratureAssistantModel`
  backend providers to reduce direct `AppKit` / macOS coupling across services,
  view models, and SwiftUI views.

## Packages

- `myleaf-0.3.5.pkg` — installer (recommended)
- `myleaf-0.3.5.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.5.zip`
- `myleaf-uninstaller-0.3.5.pkg` / `myleaf-uninstaller-keepdata-0.3.5.pkg`

---

# myleaf 0.3.4

**Responsive hover explanation card.** The PDF hover translation card now
scales with the application window.

## Highlights

### PDF hover card
- The floating translation/role card is sized from the PDF pane width (42%,
  clamped to 340–760pt and never wider than the pane), so larger windows get
  a wider card and narrow windows never overflow.
- The PDF pane now uses a `GeometryReader`, recalculating the card width live
  as the window is resized.

## Packages

- `myleaf-0.3.4.pkg` — installer (recommended)
- `myleaf-0.3.4.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.4.zip`
- `myleaf-uninstaller-0.3.4.pkg` / `myleaf-uninstaller-keepdata-0.3.4.pkg`

---

# myleaf 0.3.3

**Multi-tab workspace.** Adds in-window tabs with browser-style commands and a
compact, stable top bar.

## Highlights

### Multi-Tab
- Compact tab bar with a `+` button; each tab owns its own document, PDF
  reader, search, assistant and compilation state. New tabs open the Welcome
  screen instead of reopening the last project.
- **Close Tab** (`⌘W`) switches to the neighboring tab; **Reopen Closed Tab**
  (`⇧⌘T`) restores the last closed tab's unsaved text, file path and PDF
  reader state (last 10 closed tabs).
- **Tabs menu**: Next Tab (`⌃Tab`), Previous Tab (`⌃⇧Tab`), select Tab 1–8
  (`⌘1`–`⌘8`) and Last Tab (`⌘9`).

### Interface polish
- Unified compact window toolbar; the toolbar and navigation title stay
  mounted across Welcome, editor and PDF reader states so the top bar height
  stays stable when switching tabs.
- Tab close button (`×`) sits inline after the title, vertically centered.
- The DeepSeek API key is read from the Keychain lazily, so launching the app
  or opening a new tab no longer triggers a Keychain prompt.

## Packages

- `myleaf-0.3.3.pkg` — installer (recommended)
- `myleaf-0.3.3.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.3.zip`
- `myleaf-uninstaller-0.3.3.pkg` / `myleaf-uninstaller-keepdata-0.3.3.pkg`

---

# myleaf 0.3.2

**PDF reading + AI assistance.** Adds a standalone PDF reader, hover
translation and role explanations powered by a user-configured DeepSeek API
key, and a Literature Assistant backed by the local pi CLI.

## Highlights

### Standalone PDF reader
- Open any PDF directly from the Welcome screen or **File → Open PDF…**
  (⌘⇧O). Closing the reader returns to the editor, or to the Welcome screen
  when it was opened from there.
- Reading mode shows the PDF full-width with Find and Literature Assistant in
  the toolbar; the LaTeX editor is hidden while reading.

### Hover translation & role explanation
- In PDF reading mode, hover over a sentence for 350 ms to see a Simplified
  Chinese translation and an explanation of its role in the surrounding text.
- Hover lookups only run in standalone PDF reading mode, never while editing a
  LaTeX preview. Results are cached per passage.
- Configure your own DeepSeek API key, base URL, and model in
  **Settings → Assistant**. The key is stored in the macOS Keychain; no
  request is made until you add one.

### Literature Assistant
- Toolbar ✨ button opens a panel with three preset queries plus free-form
  input.
- Runs the local `pi` CLI in non-interactive mode with only the `web_search`
  tool enabled (built-in tools and MCP disabled), reusing pi's existing login
  and model configuration.
- Supports stopping/cancelling and copying answers; PDF text is used as
  context while reading a PDF.

### Settings
- New **Settings → Assistant** tab for the hover toggle, DeepSeek API
  settings, and the pi executable path (auto-detected when empty).

## Packages

- `myleaf-0.3.2.pkg` — installer (recommended)
- `myleaf-0.3.2.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.2.zip`
- `myleaf-uninstaller-0.3.2.pkg` / `myleaf-uninstaller-keepdata-0.3.2.pkg`

---

# myleaf 0.3.1

**Bug fixes and editor performance.** Fixes BibTeX import edge cases, stale
syntax highlighting, and several concurrency/main-thread issues, and reduces
editor memory use on large documents.

## Highlights

### Editor
- Syntax highlighting is debounced (150 ms) while typing instead of re-running
  on every keystroke, and the editor enables non-contiguous layout to keep
  glyph-cache memory bounded on large documents.
- Stale bold formatting no longer remains after a `\command` is edited into
  plain text or a comment.
- Comments after an even number of backslashes (`\\%`) are now highlighted
  correctly.

### BibTeX import
- `@string`, `@preamble`, and `@comment` blocks and parenthesized entries
  (`@article(key, ...)`) no longer break parsing.
- Stray `@` characters are skipped; quoted values support escaped quotes and
  nested braces.

### Reliability
- Switching documents cancels the in-flight compile and terminates the running
  LaTeX process.
- Disk usage in Settings → Tools is calculated in the background instead of
  blocking the main thread.
- Removed thread-unsafe shared `DateFormatter` instances from memory and build
  logs.
- Pipelines for `--version` and `which` are drained before waiting, avoiding a
  potential deadlock with verbose tools.
- Pandoc installer temp files are cleaned up on failure, and export filenames
  replace only the final extension.
- Save As updates the document URL only after the write succeeds.

## Packages

- `myleaf-0.3.1.pkg` — installer (recommended)
- `myleaf-0.3.1.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.1.zip`
- `myleaf-uninstaller-0.3.1.pkg` / `myleaf-uninstaller-keepdata-0.3.1.pkg`

---

# myleaf 0.3.0

**In-app updates.** Settings → General → Updates can now check GitHub for a
newer release and download its installer without leaving the app.

## Highlights

### Updates
- **Check for Updates** queries the latest GitHub release and compares it with
  the running version. Version comparison is numeric-aware, so "0.3" and
  "0.3.0" are treated as equal.
- When an update exists, its release notes are shown inline with a link to the
  GitHub release.
- **Download & Install** fetches the release's `.pkg`, strips the quarantine
  flag, and opens it with Installer. The package's preinstall script quits
  myleaf and removes older copies before installing the new version.
- macOS still asks for admin approval; myleaf never silently replaces its own
  bundle. The ad-hoc-signed build therefore follows the same install path as a
  manual double-click.

## Packages

- `myleaf-0.3.pkg` — installer (recommended)
- `myleaf-0.3.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.3.zip`
- `myleaf-uninstaller-0.3.pkg` / `myleaf-uninstaller-keepdata-0.3.pkg`

---

# myleaf 0.2.0

**Search + state fixes.** Adds find-in-editor and find-in-PDF, and repairs a
set of UI state bugs around compilation, the welcome screen, IME input, and
tool installation.

## Highlights

### Search
- **Editor find bar (⌘F)** — native NSTextView find bar with incremental
  search, next/previous, match highlighting, and replace.
- **PDF search (⇧⌘F or the toolbar magnifier)** — a find bar over the preview
  highlights every match, Return and the chevrons cycle through them, with a
  match-case toggle and Esc to close. Recompiling re-runs an open search
  against the new PDF.

### Reliability
- Switching documents during a compile no longer lets the stale build
  overwrite the new document's PDF, error, or build log; superseded compiles
  are discarded.
- Cancelling the template picker from the welcome screen returns to the
  welcome screen instead of opening an empty Untitled document.
- Save / compile / export shortcuts are disabled while the welcome screen is
  showing.
- Per-document build state (log, spinner, compile token) is reset when the
  document changes.

### Editor
- Syntax highlighting is skipped while an input method has marked text, fixing
  dropped or duplicated characters during Chinese/Japanese composition.

### Settings
- Tool install progress is shown inside Settings, and Install is disabled while
  a download is running.

## Packages

- `myleaf-0.2.pkg` — installer (recommended)
- `myleaf-0.2.dmg` — drag-to-Applications image (includes uninstallers)
- `myleaf-0.2.zip`
- `myleaf-uninstaller-0.2.pkg` / `myleaf-uninstaller-keepdata-0.2.pkg`

---

# myleaf 0.1.0

**First public release.** A native macOS LaTeX editor for academic writing,
with project-aware compilation, build logs and phase timings, automatic
selection of the newest installed Tectonic engine, process memory diagnostics,
a visual Performance panel, and proper install/uninstall packages.

> Versioning note: internal development iterations were tagged `v1.x`; the
> first public release is numbered **0.1.0**.

## Highlights

### Reliability
- Settings (⌘,) opens from the welcome screen as well as the editor; the menu
  uses a scene-level value instead of a view-focused one.
- Saved window frames that fall outside the visible screen are recentered or
  clamped at launch and whenever the window becomes key.

### Upgrade safety
- The `.pkg` preinstall script quits myleaf and removes older `myleaf*.app`
  copies from `/Applications` and `~/Applications` before the new bundle is
  written, so versions never sit side by side.
- Settings → General → Installation shows the running version/path, lists all
  registered copies found by LaunchServices (including Xcode build outputs),
  and warns when more than one is present.

### Cold start
- Removed blocking launch work: `ToolManager` version probing now runs off the
  main thread and is lazily initialized (Settings/install only); engine
  detection, history restore, auto-save, and PDF-cache pruning run from a
  single `ContentView.task` start path, eliminating duplicate engine probes
  caused by SwiftUI re-evaluating the `@State` initializer.
- Memory-log replay, cache pruning, and launch-metric writes are dispatched to
  background queues.
- Launch phases are written to `~/Library/Logs/myleaf/launch-YYYYMMDD.log`
  (also OSLog category `launch`).
- Measured warm launch: first window ~0.135 s, engine ready ~0.17 s, with one
  engine probe instead of two.

### Compilation
- Compiles inside the document's own folder, so `\input{}`, images, and
  `.bib` files resolve exactly like a command-line build.
- Engine output is redirected to log files instead of pipes, eliminating the
  deadlock that could hang builds with verbose logs.
- Five-minute compilation timeout with graceful termination.
- PDFs are kept in memory, so temporary build folders are removed immediately.
- Works with Tectonic (with in-app one-click install) or pdflatex.

### Performance
- Engine detection now probes every installed Tectonic build with
  `--version` and selects the newest one (app-installed, Homebrew, or
  `/usr/local`), falling back to pdflatex only when no Tectonic is available.
- This matters: on the test machine Tectonic **0.16.9** spent 5–7 s per run on
  a bundle-index HTTP check even for a one-line document, while **0.17.0**
  completed the same warm compile in 0.20–0.37 s. The app previously preferred
  an older app-installed build over a newer system build.
- Compile wall time is broken down into preparation, engine run, PDF cache, and
  total, so regressions are visible at a glance.
- Measured result: a tiny warm document went from ~5–7 s to **~0.33 s**, and
  the 50-test suite dropped from ~19 s to **~2.9 s**.

### Build logs
- Every compilation is recorded with a timestamp, engine + version, input
  path, working directory, exact command line, full engine output, exit
  status, per-phase timings, and total duration.
- Logs are persisted to `~/Library/Logs/myleaf/build-*.log` (last 30 kept) and
  can be viewed in-app via the toolbar, the error panel, or **Build → Show
  Build Log** (⌘⇧L).
- The log panel supports copy, reveal-in-Finder, and opening the logs folder.
- Compilation progress now shows the current phase (detecting engine, running
  engine, loading PDF), and phases are also written to the unified system log.

### Diagnostics
- Settings is now tabbed (General / Tools / Performance).
- The **Performance** tab shows a live physical-footprint chart with selectable
  1/5/15/30-minute windows, current/peak/resident counters, and a "Sample Now"
  action.
- A per-compile chart breaks each build into preparation / engine / PDF cache
  time, with a recent-build list (status, engine version, duration, PDF size),
  average of the last five successful builds, and a Clear action.
- Footprint is sampled every 2 s with `task_info(TASK_VM_INFO)` (very low
  overhead) and published to SwiftUI.
- One sample per minute is persisted to
  `~/Library/Logs/myleaf/memory-YYYYMMDD.jsonl`; the last 7 days are kept.
- The previous automatic `leaks` CLI loop (which suspended the process every
  minute) has been removed; memory monitoring is now lightweight and also
  available in Release builds.

### Memory optimizations
- PDF previews are now file-backed: each compile is moved to
  `~/Library/Caches/myleaf/pdfs` (max 3 files) and opened with
  `PDFDocument(url:)` instead of retaining a full `Data` copy. The previous
  preview file is removed when a new one is shown.
- The editor's undo history is capped at 100 levels; NSTextView's default is
  unlimited, which retains many full snapshots while editing large documents.
- Profiling with `footprint`/`vmmap` shows the idle process at ~69 MB:
  ~28 MB IOSurface (window/layer buffers), ~27 MB malloc zones, and ~14 MB
  frameworks/assets. Idle memory is therefore close to the AppKit/SwiftUI
  floor; the largest controllable wins are large-PDF and long-editing peaks.

### Editor
- Syntax highlighting now gives comments the final word, ignores escaped `%`,
  and colors `\begin`/`\end` and math delimiters correctly.
- Re-highlights automatically when macOS switches between light and dark mode.
- Preserves scroll position and cursor when a template or recent project is
  loaded.
- Opens legacy .tex files using detected encodings with a Latin-1 fallback.

### App & packaging
- New app icon (all macOS sizes).
- Universal binary: Apple Silicon + Intel.
- Minimum supported macOS is now 14.0 (Sonoma), matching the README.
- Reproducible release packaging: `scripts/package-app.sh` produces an
  installer `.pkg`, a full uninstaller `.pkg`, a keep-data uninstaller `.pkg`,
  a DMG, a ZIP, and `SHA256SUMS.txt`.
- Three supported macOS modes: full install, full uninstall (app + data), and
  uninstall-while-keeping-data (app only; settings, history, tools, and logs
  are preserved for the next install).
- The installer package puts myleaf in `/Applications`; the full uninstaller
  removes the bundle, app-managed tools, build logs, caches, preferences,
  saved state, and the legacy sandbox container. Projects and system
  TeX/Pandoc installs are left untouched.
- The DMG includes both uninstaller packages.
- Hardened Runtime; ad-hoc signed (no paid Developer ID).
- Fixed the anti-debug `PT_DENY_ATTACH` constant.

### Stability
- Tectonic installer is MainActor-isolated, validates HTTP responses, extracts
  into a temp directory, locates the binary recursively, and cleans up.
- Pandoc export no longer calls `NSSavePanel` from a background executor and
  cannot deadlock on stderr.
- Removed the hardcoded developer-specific template path.
- Added compiler, build-log, memory-monitor, and view-model integration tests.
- Unit tests run serially by default to avoid concurrent Tectonic cache
  contention.

## Installation

Choose one:

- **Installer package (recommended):** double-click `myleaf-0.1.pkg` and follow
  the Installer. myleaf is installed to `/Applications`.
- **DMG:** open `myleaf-0.1.dmg` and drag **myleaf** into **Applications**.
- **ZIP:** unzip `myleaf-0.1.zip` and move **myleaf** to **Applications**.

First launch only: right-click **myleaf** → **Open** if Gatekeeper blocks it,
or run:

```bash
xattr -dr com.apple.quarantine /Applications/myleaf.app
```

If no LaTeX engine is found, open Settings (⌘,) and install Tectonic with one
click.

## Uninstall

**Full uninstall** — double-click `myleaf-uninstaller-0.1.pkg` (DMG:
`Uninstall myleaf.pkg`). It quits myleaf and removes:

- `/Applications/myleaf.app`
- `~/Library/Application Support/myleaf` (Tectonic/Pandoc installed by the app)
- `~/Library/Logs/myleaf`
- Tectonic cache, app cache, preferences, saved state, and the legacy sandbox
  container

**Uninstall but keep data** — double-click
`myleaf-uninstaller-keepdata-0.1.pkg` (DMG: `Uninstall myleaf (keep data).pkg`).
It removes only `/Applications/myleaf.app`; tools, build logs, preferences,
recent-project history, and caches remain so a later install restores your
setup.

`.tex` projects and system TeX/Pandoc installations are never removed. Manual
commands for both modes are listed in the README.

**Requirements:** macOS 14.0 or later, Apple Silicon or Intel.

## Verification

- `codesign --verify --deep --strict /Applications/myleaf.app`
- Checksums for the DMG and ZIP are published in `SHA256SUMS.txt`.

## Known limitations

- Builds and packages are ad-hoc signed, so Gatekeeper shows an "unidentified
  developer" warning on other Macs until Developer ID certificates are
  configured. Right-click → Open works for both the app and the `.pkg`.
- Word export requires Pandoc (installed from within the app).
- pdflatex fallback runs a single pass; Tectonic performs automatic reruns.
