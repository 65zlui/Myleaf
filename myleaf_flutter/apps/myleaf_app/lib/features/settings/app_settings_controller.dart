import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/platform_stores.dart';

class AppSettingsState {
  final bool autoSaveEnabled;
  final int autoSaveIntervalSeconds;

  const AppSettingsState({
    this.autoSaveEnabled = false,
    this.autoSaveIntervalSeconds = 30,
  });

  AppSettingsState copyWith({
    bool? autoSaveEnabled,
    int? autoSaveIntervalSeconds,
  }) {
    return AppSettingsState(
      autoSaveEnabled: autoSaveEnabled ?? this.autoSaveEnabled,
      autoSaveIntervalSeconds:
          autoSaveIntervalSeconds ?? this.autoSaveIntervalSeconds,
    );
  }
}

/// Persisted general editor preferences mirroring native macOS `SettingsView`.
class AppSettingsController extends Notifier<AppSettingsState> {
  static const _autoSaveKey = 'settings.autoSaveEnabled';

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

    final saved = await ref.read(keyValueStoreProvider).getBool(_autoSaveKey);
    if (_dirtyBeforeLoad || saved == null) return;
    state = state.copyWith(autoSaveEnabled: saved);
  }

  Future<void> setAutoSaveEnabled(bool enabled) async {
    _dirtyBeforeLoad = true;
    state = state.copyWith(autoSaveEnabled: enabled);
    await ref.read(keyValueStoreProvider).setBool(_autoSaveKey, enabled);
  }
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettingsState>(
  AppSettingsController.new,
);
