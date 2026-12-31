import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/platform_stores.dart';

class AppSettingsState {
  final bool autoSaveEnabled;
  final int autoSaveIntervalSeconds;
  final String tectonicBundleUrl;

  const AppSettingsState({
    this.autoSaveEnabled = false,
    this.autoSaveIntervalSeconds = 30,
    this.tectonicBundleUrl = '',
  });

  AppSettingsState copyWith({
    bool? autoSaveEnabled,
    int? autoSaveIntervalSeconds,
    String? tectonicBundleUrl,
  }) {
    return AppSettingsState(
      autoSaveEnabled: autoSaveEnabled ?? this.autoSaveEnabled,
      autoSaveIntervalSeconds:
          autoSaveIntervalSeconds ?? this.autoSaveIntervalSeconds,
      tectonicBundleUrl: tectonicBundleUrl ?? this.tectonicBundleUrl,
    );
  }
}

/// Persisted general & engine preferences mirroring native macOS `SettingsView`.
class AppSettingsController extends Notifier<AppSettingsState> {
  static const _autoSaveKey = 'settings.autoSaveEnabled';
  static const _bundleUrlKey = 'settings.tectonicBundleUrl';

  bool _loaded = false;
  bool _dirtyBeforeLoad = false;

  @override
  AppSettingsState build() {
    Future<void>.microtask(loadIfNeeded);
    return const AppSettingsState();
  }

  Future<void> loadIfNeeded() async {
    if (_loaded) return;
    _loaded = true;

    final kv = ref.read(keyValueStoreProvider);
    final savedAutoSave = await kv.getBool(_autoSaveKey);
    final savedBundleUrl = await kv.getString(_bundleUrlKey);
    if (_dirtyBeforeLoad) return;

    state = state.copyWith(
      autoSaveEnabled: savedAutoSave ?? state.autoSaveEnabled,
      tectonicBundleUrl: savedBundleUrl ?? state.tectonicBundleUrl,
    );
  }

  Future<void> setAutoSaveEnabled(bool enabled) async {
    _dirtyBeforeLoad = true;
    state = state.copyWith(autoSaveEnabled: enabled);
    await ref.read(keyValueStoreProvider).setBool(_autoSaveKey, enabled);
  }

  Future<void> setTectonicBundleUrl(String url) async {
    _dirtyBeforeLoad = true;
    final clean = url.trim();
    state = state.copyWith(tectonicBundleUrl: clean);
    await ref.read(keyValueStoreProvider).setString(
          _bundleUrlKey,
          clean.isEmpty ? null : clean,
        );
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettingsState>(
  AppSettingsController.new,
);
