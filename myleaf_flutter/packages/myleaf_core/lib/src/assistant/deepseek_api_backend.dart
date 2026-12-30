import 'dart:convert';

import 'package:http/http.dart' as http;

import 'assistant_models.dart';

class AssistantException implements Exception {
  final String message;
  const AssistantException(this.message);

  @override
  String toString() => message;
}

/// Pure-Dart OpenAI-compatible chat completions backend for DeepSeek.
/// Works identically across macOS, Windows, Linux, Chromebook Web, iOS, and Android.
class DeepSeekApiBackend implements AssistantBackend {
  final Uri endpoint;
  final String apiKey;
  final String model;
  final http.Client _client;

  DeepSeekApiBackend({
    required Uri baseUri,
    required this.apiKey,
    this.model = 'deepseek-chat',
    http.Client? client,
  })  : endpoint = normalizeEndpoint(baseUri),
        _client = client ?? http.Client();

  static Uri normalizeEndpoint(Uri baseUri) {
    final trimmed = baseUri.toString().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.endsWith('/chat/completions')) {
      return Uri.parse(trimmed);
    }
    return Uri.parse('$trimmed/chat/completions');
  }

  @override
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const AssistantException(
        'No DeepSeek API key configured. Open Settings to add one.',
      );
    }

    final response = await _client
        .post(
          endpoint,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $key',
          },
          body: jsonEncode({
            'model': model,
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userPrompt},
            ],
            'temperature': 0.2,
            'stream': false,
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = 'HTTP ${response.statusCode}';
      try {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final err = decoded['error'] as Map<String, dynamic>?;
        final msg = err?['message'] as String?;
        if (msg != null && msg.isNotEmpty) detail = msg;
      } catch (_) {}
      throw AssistantException('Assistant service error: $detail');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final choices = decoded['choices'] as List<dynamic>? ?? const [];
    if (choices.isEmpty) {
      throw const AssistantException('The assistant returned an empty response.');
    }
    final first = choices.first as Map<String, dynamic>;
    final message = first['message'] as Map<String, dynamic>?;
    final content = (message?['content'] as String? ?? '').trim();
    if (content.isEmpty) {
      throw const AssistantException('The assistant returned an unreadable response.');
    }
    return content;
  }
}
