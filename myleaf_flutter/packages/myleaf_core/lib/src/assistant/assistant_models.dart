class HoverContext {
  final String passage;
  final String surrounding;
  final int? pageNumber;
  final String? documentName;

  const HoverContext({
    required this.passage,
    required this.surrounding,
    this.pageNumber,
    this.documentName,
  });
}

class HoverExplanation {
  final String translation;
  final String role;

  const HoverExplanation({
    required this.translation,
    required this.role,
  });
}

abstract interface class AssistantBackend {
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
  });
}
