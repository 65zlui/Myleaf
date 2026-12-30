import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/platform_stores.dart';

/// Persists recent `.tex` and `.pdf` file paths (most recent first, capped at 10)
/// via the cross-platform [KeyValueStore] (`shared_preferences`).
class ProjectHistoryController extends Notifier<List<String>> {
  static const _storageKey = 'recentProjectPaths';
  static const int maxItems = 10;

  bool _loaded = false;
  bool _dirtyBeforeLoad = false;

  @override
  List<String> build() {
    Future<void>.microtask(loadIfNeeded);
    return const [];
  }

  Future<void> loadIfNeeded() async {
    if (_loaded) return;
    _loaded = true;

    final kv = ref.read(keyValueStoreProvider);
    final saved = await kv.getStringList(_storageKey);
    if (_dirtyBeforeLoad) return;

    state = _normalize(saved);
  }

  Future<void> record(String? path) async {
    final trimmed = path?.trim() ?? '';
    if (trimmed.isEmpty) return;

    _dirtyBeforeLoad = true;
    final next = _normalize([trimmed, ...state]);
    state = next;
    await ref.read(keyValueStoreProvider).setStringList(_storageKey, next);
  }

  Future<void> remove(String path) async {
    _dirtyBeforeLoad = true;
    final next = state.where((p) => p != path).toList();
    state = next;
    await ref.read(keyValueStoreProvider).setStringList(_storageKey, next);
  }

  Future<void> clear() async {
    _dirtyBeforeLoad = true;
    state = const [];
    await ref.read(keyValueStoreProvider).setStringList(_storageKey, const []);
  }

  List<String> _normalize(List<String> raw) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      final trimmed = item.trim();
      if (trimmed.isEmpty || !seen.add(trimmed)) continue;
      result.add(trimmed);
      if (result.length >= maxItems) break;
    }
    return result;
  }
}

final projectHistoryProvider =
    NotifierProvider<ProjectHistoryController, List<String>>(
  ProjectHistoryController.new,
);
