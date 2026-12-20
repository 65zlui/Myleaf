import Foundation
import Observation

/// State and actions for the Literature Assistant panel (pi CLI + web_search).
@Observable
@MainActor
final class LiteratureAssistantModel {
    static let presetQueries: [String] = [
        "总结当前文献的核心贡献与结论",
        "查找并列出与当前文献最相关的代表性工作",
        "根据当前文献内容，推荐可以进一步检索的关键主题或术语"
    ]

    private(set) var isRunning = false
    private(set) var answer: String?
    private(set) var errorMessage: String?
    private(set) var lastQuery: String?

    private let backendProvider: @MainActor () -> Result<any AssistantBackend, AssistantError>
    private var task: Task<Void, Never>?

    init(
        backendProvider: @escaping @MainActor () -> Result<any AssistantBackend, AssistantError> = LiteratureAssistantModel.defaultBackendProvider
    ) {
        self.backendProvider = backendProvider
    }

    static func defaultBackendProvider() -> Result<any AssistantBackend, AssistantError> {
        #if os(macOS)
        guard let path = PiCLIBackend.resolveExecutable(configuredPath: AssistantSettings.shared.piPath) else {
            return .failure(.backendUnavailable("pi CLI not found. Install pi or set its path in Settings → Assistant."))
        }
        return .success(PiCLIBackend(executablePath: path))
        #else
        return .failure(.backendUnavailable("Local pi CLI backend is unavailable on this platform."))
        #endif
    }

    func run(_ query: String, documentContext: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        task?.cancel()
        isRunning = true
        answer = nil
        errorMessage = nil
        lastQuery = trimmed

        let backend: any AssistantBackend
        switch backendProvider() {
        case .success(let resolved):
            backend = resolved
        case .failure(let error):
            isRunning = false
            errorMessage = error.errorDescription
            return
        }
        let systemPrompt = """
        You are a literature research assistant inside a LaTeX editor. Use the web_search tool to find relevant academic literature and web pages. Answer in Simplified Chinese, be concise, and list the sources with URLs. Do not modify files.
        """
        let context = String(documentContext.prefix(12_000))
        let userPrompt = """
        User request: \(trimmed)

        Current document context (may be truncated):
        \(context)
        """

        task = Task { [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    self.isRunning = false
                    self.task = nil
                }
            }
            do {
                let result = try await backend.complete(systemPrompt: systemPrompt, userPrompt: userPrompt)
                guard !Task.isCancelled else { return }
                self.answer = result
            } catch {
                guard !Task.isCancelled else { return }
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    /// Drops cached answer/error text under memory pressure.
    func releaseCaches() {
        guard !isRunning else { return }
        answer = nil
        errorMessage = nil
    }
}
