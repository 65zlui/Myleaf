import Foundation
import Observation

/// Persisted settings for the AI assistant features. The API key lives in the
/// Keychain; non-secret options use UserDefaults.
@Observable
@MainActor
final class AssistantSettings {
    static let shared = AssistantSettings()

    private enum Keys {
        static let baseURL = "assistantBaseURL"
        static let model = "assistantModel"
        static let hoverEnabled = "assistantHoverEnabled"
        static let piPath = "assistantPiPath"
    }

    private static let apiKeyAccount = "assistant.deepseek.apiKey"
    private static let defaultBaseURL = "https://api.deepseek.com/v1"
    private static let defaultModel = "deepseek-chat"

    private let secretStore: any SecretStoring
    private let defaults: any KeyValueStoring

    var apiKey: String {
        didSet {
            guard !isLoadingKeychainValue else { return }
            apiKeyLoaded = true
            secretStore.set(apiKey, for: Self.apiKeyAccount)
        }
    }

    private var apiKeyLoaded = false
    private var isLoadingKeychainValue = false

    var baseURL: String {
        didSet { defaults.set(baseURL, forKey: Keys.baseURL) }
    }

    var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    var hoverEnabled: Bool {
        didSet { defaults.set(hoverEnabled, forKey: Keys.hoverEnabled) }
    }

    var piPath: String {
        didSet { defaults.set(piPath, forKey: Keys.piPath) }
    }

    var hasAPIKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var effectiveBaseURL: String {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.defaultBaseURL : trimmed
    }

    var effectiveModel: String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.defaultModel : trimmed
    }

    /// Reads the API key lazily so launching the app or opening a tab never
    /// triggers a Keychain prompt before the assistant is actually used.
    func loadAPIKeyIfNeeded() {
        guard !apiKeyLoaded else { return }
        apiKeyLoaded = true
        let stored = secretStore.string(for: Self.apiKeyAccount) ?? ""
        isLoadingKeychainValue = true
        apiKey = stored
        isLoadingKeychainValue = false
    }

    init(
        secretStore: any SecretStoring = KeychainStore.shared,
        defaults: any KeyValueStoring = UserDefaultsKeyValueStore()
    ) {
        self.secretStore = secretStore
        self.defaults = defaults
        apiKey = ""
        baseURL = defaults.string(forKey: Keys.baseURL) ?? Self.defaultBaseURL
        model = defaults.string(forKey: Keys.model) ?? Self.defaultModel
        if defaults.object(forKey: Keys.hoverEnabled) == nil {
            hoverEnabled = true
        } else {
            hoverEnabled = defaults.bool(forKey: Keys.hoverEnabled)
        }
        piPath = defaults.string(forKey: Keys.piPath) ?? ""
    }

    func makeDeepSeekBackend() throws -> DeepSeekAPIBackend {
        loadAPIKeyIfNeeded()
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw AssistantError.missingAPIKey }
        let urlString = effectiveBaseURL
        guard let url = URL(string: urlString), url.scheme != nil, url.host != nil else {
            throw AssistantError.invalidConfiguration("Base URL is not valid.")
        }
        return DeepSeekAPIBackend(baseURL: url, apiKey: key, model: effectiveModel)
    }
}
