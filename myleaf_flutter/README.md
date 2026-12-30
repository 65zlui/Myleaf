# myleaf_flutter

Cross-platform monorepo for **myleaf** targeting:
- **macOS** (Apple Silicon & Intel — reuses existing `~/Library/Caches/Tectonic` and `~/Library/Application Support/myleaf/bin`)
- **Windows** (`%LOCALAPPDATA%\myleaf`)
- **Chromebook** (Flutter Web / PWA via `myleaf_platform_remote`)
- **iOS & Android** (future — reuses `myleaf_core`, `myleaf_platform_remote`, and responsive mobile layout)

## Architecture

```text
myleaf_flutter/
├── packages/
│   ├── myleaf_core/              # Pure Dart (no Flutter dependency)
│   ├── myleaf_platform_desktop/  # macOS / Windows / Linux (local Tectonic, Pandoc, pi CLI)
│   └── myleaf_platform_remote/   # Chromebook Web + future iOS / Android (HTTP backend)
└── apps/
    └── myleaf_app/               # Flutter UI (Desktop / Tablet / Mobile responsive shell)
```

## Quick Start (after installing Flutter)

```bash
# 1. Install Flutter SDK (macOS)
brew install --cask flutter
flutter doctor

# 2. Generate platform runner folders (keep existing lib/ and pubspec.yaml)
cd myleaf_flutter/apps/myleaf_app
flutter create --platforms=macos,windows,web .

# 3. Resolve dependencies and run pure-Dart core tests
cd ../../packages/myleaf_core
dart pub get
dart test

# 4. Run app
cd ../../apps/myleaf_app
flutter pub get
flutter run -d macos
# or for Chromebook / Web:
flutter run -d chrome
```
