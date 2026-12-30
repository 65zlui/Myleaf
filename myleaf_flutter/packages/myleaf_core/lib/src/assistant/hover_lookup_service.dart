import 'dart:convert';

import 'assistant_models.dart';

class HoverLookupService {
  final AssistantBackend backend;

  const HoverLookupService(this.backend);

  Future<HoverExplanation> explain(HoverContext context) async {
    const systemPrompt = '''
You are a reading assistant inside a LaTeX editor. The user selects or hovers over a short passage from an academic paper.
1. Translate the passage accurately into Simplified Chinese, preserving technical terms, symbols, and formulas.
2. Explain in Simplified Chinese what role this passage plays in the surrounding text (for example: definition, motivation, method step, experiment setup, result, comparison, or transition).
Reply ONLY with a valid JSON object with exactly these string fields: {"translation": "...", "role": "..."}
Do not wrap the JSON in markdown fences or add any other text.''';

    final pagePart = context.pageNumber != null ? 'Page: ${context.pageNumber}\n' : '';
    final surrounding = context.surrounding.length > 1600
        ? context.surrounding.substring(0, 1600)
        : context.surrounding;
    final passage = context.passage.length > 600
        ? context.passage.substring(0, 600)
        : context.passage;

    final userPrompt = '''
Document: ${context.documentName ?? 'Untitled'}
${pagePart}Surrounding text:
$surrounding

Passage to translate and explain:
$passage''';

    final raw = await backend.complete(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
    );
    return parse(raw);
  }

  static HoverExplanation parse(String raw) {
    final trimmed = raw.trim();
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start >= 0 && end >= start) {
      final jsonText = trimmed.substring(start, end + 1);
      try {
        final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
        return HoverExplanation(
          translation: (decoded['translation'] as String? ?? '').trim(),
          role: (decoded['role'] as String? ?? '').trim(),
        );
      } catch (_) {
        // Fall through to raw text fallback.
      }
    }
    return HoverExplanation(translation: trimmed, role: '');
  }
}
