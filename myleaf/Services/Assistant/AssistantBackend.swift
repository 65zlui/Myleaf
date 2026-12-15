import Foundation

/// Errors surfaced by the assistant features.
enum AssistantError: LocalizedError {
    case missingAPIKey
    case invalidConfiguration(String)
    case network(String)
    case server(String)
    case invalidResponse
    case backendUnavailable(String)
    case timeout
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No DeepSeek API key is configured. Add one in Settings → Assistant."
        case .invalidConfiguration(let detail):
            return "Invalid assistant configuration: \(detail)"
        case .network(let detail):
            return "Request failed: \(detail)"
        case .server(let detail):
            return "Assistant service error: \(detail)"
        case .invalidResponse:
            return "The assistant returned an unreadable response."
        case .backendUnavailable(let detail):
            return "Assistant backend unavailable: \(detail)"
        case .timeout:
            return "The request timed out."
        case .cancelled:
            return "Request cancelled."
        }
    }
}

/// One sentence-level PDF passage plus the surrounding context sent to the model.
struct HoverContext: Equatable {
    let passage: String
    let surrounding: String
    let pageNumber: Int?
    let documentName: String?
}

/// Result of a hover lookup. The model is asked to return JSON with both fields.
struct HoverExplanation: Codable, Equatable {
    let translation: String
    let role: String
}

/// Strategy boundary between the UI and the concrete assistant transport.
/// `DeepSeekAPIBackend` handles the low-latency hover requests; `PiCLIBackend`
/// drives the locally installed pi CLI with its web-search extension.
protocol AssistantBackend {
    func complete(systemPrompt: String, userPrompt: String) async throws -> String
}
