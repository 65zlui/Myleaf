import Foundation

/// Builds the hover prompt and parses the translation/role JSON response.
struct HoverLookupService {
    let backend: AssistantBackend

    func explain(_ context: HoverContext) async throws -> HoverExplanation {
        let systemPrompt = """
        You are a reading assistant inside a macOS LaTeX editor. The user hovers over a short passage from an academic paper.
        1. Translate the passage accurately into Simplified Chinese, preserving technical terms, symbols, and formulas.
        2. Explain in Simplified Chinese what role this passage plays in the surrounding text (for example: definition, motivation, method step, experiment setup, result, comparison, or transition).
        Reply ONLY with a valid JSON object with exactly these string fields: {"translation": "...", "role": "..."}
        Do not wrap the JSON in markdown fences or add any other text.
        """

        let pagePart = context.pageNumber.map { "Page: \($0)\n" } ?? ""
        let surrounding = String(context.surrounding.prefix(1600))
        let passage = String(context.passage.prefix(600))
        let userPrompt = """
        Document: \(context.documentName ?? "Untitled")
        \(pagePart)Surrounding text:
        \(surrounding)

        Passage to translate and explain:
        \(passage)
        """

        let raw = try await backend.complete(systemPrompt: systemPrompt, userPrompt: userPrompt)
        return Self.parse(raw)
    }

    /// Extracts the first JSON object from the reply and falls back to showing
    /// the raw text if the model did not follow the JSON instruction.
    static func parse(_ raw: String) -> HoverExplanation {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "{"),
           let end = trimmed.lastIndex(of: "}"),
           start <= end {
            let jsonText = String(trimmed[start...end])
            if let data = jsonText.data(using: .utf8),
               let parsed = try? JSONDecoder().decode(HoverExplanation.self, from: data) {
                return HoverExplanation(
                    translation: parsed.translation.trimmingCharacters(in: .whitespacesAndNewlines),
                    role: parsed.role.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
        }
        return HoverExplanation(translation: trimmed, role: "")
    }
}
