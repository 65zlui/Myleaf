import SwiftUI

/// Settings tab for the DeepSeek hover helper and the pi CLI literature assistant.
struct AssistantSettingsView: View {
    @Bindable var settings: AssistantSettings
    @State private var detectedPiPath: String?

    var body: some View {
        Form {
            Section("PDF Hover Explanation") {
                Toggle("Enable hover translation and explanation", isOn: $settings.hoverEnabled)
                Text("Available in standalone PDF reading mode (File → Open PDF… or the Welcome screen). Hover over a sentence for 350 ms to translate it and see its role in the text.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("DeepSeek API") {
                SecureField("API Key", text: $settings.apiKey, prompt: Text("sk-..."))
                TextField("Base URL", text: $settings.baseURL, prompt: Text("https://api.deepseek.com/v1"))
                TextField("Model", text: $settings.model, prompt: Text("deepseek-chat"))
                Text("The API key is stored in the macOS Keychain. Only the hovered passage, nearby context, and page document name are sent to this endpoint.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Literature Assistant (pi CLI)") {
                TextField("pi executable path", text: $settings.piPath, prompt: Text("Auto-detect when empty"))
                if let path = detectedPiPath {
                    LabeledContent("Detected", value: path)
                } else {
                    Label("Checking for pi CLI…", systemImage: "hourglass")
                        .foregroundStyle(.secondary)
                }
                Text("The assistant runs pi in non-interactive mode with only the web_search tool enabled, reusing pi's own login and model configuration.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(8)
        .task {
            settings.loadAPIKeyIfNeeded()
        }
        .task(id: settings.piPath) {
            let configured = settings.piPath
            let path = await Task.detached(priority: .utility) {
                PiCLIBackend.resolveExecutable(configuredPath: configured)
            }.value
            detectedPiPath = path
        }
    }
}
