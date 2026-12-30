import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myleaf_core/myleaf_core.dart';

import '../storage/platform_stores.dart';

class AssistantState {
  final String baseUrl;
  final String model;
  final String apiKey;
  final bool hoverEnabled;
  final String piPath;
  final String? activePassage;
  final HoverExplanation? explanation;
  final bool isLoading;
  final String? errorMessage;

  const AssistantState({
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.model = 'deepseek-chat',
    this.apiKey = '',
    this.hoverEnabled = true,
    this.piPath = '',
    this.activePassage,
    this.explanation,
    this.isLoading = false,
    this.errorMessage,
  });

  bool get hasApiKey => apiKey.trim().isNotEmpty;
  bool get hasVisibleCard =>
      activePassage != null &&
      (isLoading || explanation != null || errorMessage != null);

  AssistantState copyWith({
    String? baseUrl,
    String? model,
    String? apiKey,
    bool? hoverEnabled,
    String? piPath,
    String? activePassage,
    bool clearPassage = false,
    HoverExplanation? explanation,
    bool clearExplanation = false,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AssistantState(
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      apiKey: apiKey ?? this.apiKey,
      hoverEnabled: hoverEnabled ?? this.hoverEnabled,
      piPath: piPath ?? this.piPath,
      activePassage: clearPassage ? null : (activePassage ?? this.activePassage),
      explanation: clearExplanation ? null : (explanation ?? this.explanation),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Overridable factory so unit tests can inject a deterministic mock backend.
final assistantBackendFactoryProvider =
    Provider<AssistantBackend Function(AssistantState)>((ref) {
  return (settings) => DeepSeekApiBackend(
        baseUri: Uri.parse(
          settings.baseUrl.trim().isEmpty
              ? 'https://api.deepseek.com/v1'
              : settings.baseUrl.trim(),
        ),
        apiKey: settings.apiKey,
        model: settings.model.trim().isEmpty
            ? 'deepseek-chat'
            : settings.model.trim(),
      );
});

class AssistantController extends Notifier<AssistantState> {
  static const _apiKeyStorageKey = 'assistant.deepseek.apiKey';
  static const _baseUrlKey = 'assistant.baseUrl';
  static const _modelKey = 'assistant.model';
  static const _hoverEnabledKey = 'assistant.hoverEnabled';
  static const _piPathKey = 'assistant.piPath';

  final Map<String, HoverExplanation> _cache = {};
  static const int _maxCacheEntries = 50;
  int _requestId = 0;
  bool _loaded = false;
  bool _dirtyBeforeLoad = false;

  @override
  AssistantState build() {
    Future<void>.microtask(loadSettingsIfNeeded);
    return const AssistantState();
  }

  Future<void> loadSettingsIfNeeded() async {
    if (_loaded) return;
    _loaded = true;

    final kv = ref.read(keyValueStoreProvider);
    final secrets = ref.read(secretStoreProvider);
    final savedBaseUrl = await kv.getString(_baseUrlKey);
    final savedModel = await kv.getString(_modelKey);
    final savedHover = await kv.getBool(_hoverEnabledKey);
    final savedPiPath = await kv.getString(_piPathKey);
    final savedKey = await secrets.read(_apiKeyStorageKey);

    // Do not overwrite settings written explicitly before async load completed.
    if (_dirtyBeforeLoad) return;

    state = state.copyWith(
      baseUrl: (savedBaseUrl != null && savedBaseUrl.isNotEmpty)
          ? savedBaseUrl
          : state.baseUrl,
      model: (savedModel != null && savedModel.isNotEmpty)
          ? savedModel
          : state.model,
      hoverEnabled: savedHover ?? state.hoverEnabled,
      piPath: savedPiPath ?? state.piPath,
      apiKey: savedKey ?? state.apiKey,
    );
  }

  Future<void> updateSettings({
    required String baseUrl,
    required String model,
    required String apiKey,
    bool? hoverEnabled,
    String? piPath,
  }) async {
    _dirtyBeforeLoad = true;
    final cleanBaseUrl = baseUrl.trim().isEmpty
        ? 'https://api.deepseek.com/v1'
        : baseUrl.trim();
    final cleanModel = model.trim().isEmpty ? 'deepseek-chat' : model.trim();
    final cleanKey = apiKey.trim();
    final nextHover = hoverEnabled ?? state.hoverEnabled;
    final nextPiPath = (piPath ?? state.piPath).trim();

    state = state.copyWith(
      baseUrl: cleanBaseUrl,
      model: cleanModel,
      apiKey: cleanKey,
      hoverEnabled: nextHover,
      piPath: nextPiPath,
    );

    final kv = ref.read(keyValueStoreProvider);
    final secrets = ref.read(secretStoreProvider);
    await kv.setString(_baseUrlKey, cleanBaseUrl);
    await kv.setString(_modelKey, cleanModel);
    await kv.setBool(_hoverEnabledKey, nextHover);
    await kv.setString(_piPathKey, nextPiPath);
    await secrets.write(_apiKeyStorageKey, cleanKey);
  }

  Future<void> setHoverEnabled(bool enabled) async {
    _dirtyBeforeLoad = true;
    state = state.copyWith(hoverEnabled: enabled);
    await ref.read(keyValueStoreProvider).setBool(_hoverEnabledKey, enabled);
  }

  Future<void> setPiPath(String path) async {
    _dirtyBeforeLoad = true;
    final trimmed = path.trim();
    state = state.copyWith(piPath: trimmed);
    await ref.read(keyValueStoreProvider).setString(_piPathKey, trimmed);
  }

  Future<void> inspect(HoverContext context) async {
    await loadSettingsIfNeeded();
    if (!state.hoverEnabled) return;

    final passage = context.passage.trim();
    if (passage.isEmpty) return;

    final requestId = ++_requestId;
    final cacheKey = '$passage\u001F${context.surrounding}';
    final cached = _cache[cacheKey];
    if (cached != null) {
      state = state.copyWith(
        activePassage: passage,
        explanation: cached,
        isLoading: false,
        clearError: true,
      );
      return;
    }

    if (!state.hasApiKey) {
      state = state.copyWith(
        activePassage: passage,
        clearExplanation: true,
        isLoading: false,
        errorMessage: 'No DeepSeek API key configured. Open Settings to add one.',
      );
      return;
    }

    state = state.copyWith(
      activePassage: passage,
      clearExplanation: true,
      isLoading: true,
      clearError: true,
    );

    try {
      final backend = ref.read(assistantBackendFactoryProvider)(state);
      final service = HoverLookupService(backend);
      final result = await service.explain(context);
      if (_requestId != requestId) return;

      if (_cache.length >= _maxCacheEntries) {
        _cache.clear();
      }
      _cache[cacheKey] = result;

      state = state.copyWith(
        explanation: result,
        isLoading: false,
        clearError: true,
      );
    } catch (error) {
      if (_requestId != requestId) return;
      state = state.copyWith(
        clearExplanation: true,
        isLoading: false,
        errorMessage: error.toString(),
      );
    }
  }

  void clearCard() {
    _requestId++;
    state = state.copyWith(
      clearPassage: true,
      clearExplanation: true,
      isLoading: false,
      clearError: true,
    );
  }
}

final assistantProvider = NotifierProvider<AssistantController, AssistantState>(
  AssistantController.new,
);
