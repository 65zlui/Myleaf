import Foundation

/// OpenAI-compatible chat completions client for DeepSeek.
struct DeepSeekAPIBackend: AssistantBackend {
    let endpoint: URL
    let apiKey: String
    let model: String
    let session: URLSession

    init(baseURL: URL, apiKey: String, model: String, session: URLSession = .shared) {
        let trimmed = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.hasSuffix("/chat/completions") {
            endpoint = URL(string: trimmed) ?? baseURL
        } else {
            endpoint = URL(string: trimmed + "/chat/completions") ?? baseURL
        }
        self.apiKey = apiKey
        self.model = model
        self.session = session
    }

    func complete(systemPrompt: String, userPrompt: String) async throws -> String {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload = ChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: systemPrompt),
                .init(role: "user", content: userPrompt)
            ],
            temperature: 0.2,
            stream: false
        )
        request.httpBody = try JSONEncoder().encode(payload)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AssistantError.network("Invalid server response.")
            }
            guard (200..<300).contains(http.statusCode) else {
                let detail = Self.errorMessage(from: data) ?? "HTTP \(http.statusCode)"
                throw AssistantError.server(detail)
            }
            let decoded: ChatResponse
            do {
                decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
            } catch {
                throw AssistantError.invalidResponse
            }
            guard let content = decoded.choices.first?.message.content?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !content.isEmpty else {
                throw AssistantError.invalidResponse
            }
            return content
        } catch let error as AssistantError {
            throw error
        } catch let error as URLError {
            if error.code == .cancelled { throw AssistantError.cancelled }
            if error.code == .timedOut { throw AssistantError.timeout }
            throw AssistantError.network(error.localizedDescription)
        } catch {
            throw AssistantError.network(error.localizedDescription)
        }
    }

    private static func errorMessage(from data: Data) -> String? {
        guard let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data) else {
            if let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty {
                return String(text.prefix(300))
            }
            return nil
        }
        return envelope.error?.message
    }

    private struct ChatRequest: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }
        let model: String
        let messages: [Message]
        let temperature: Double
        let stream: Bool
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
            }
            let message: Message
        }
        let choices: [Choice]
    }

    private struct APIErrorEnvelope: Decodable {
        struct APIError: Decodable {
            let message: String?
        }
        let error: APIError?
    }
}
