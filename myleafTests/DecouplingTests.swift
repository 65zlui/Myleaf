import Testing
import Foundation
@testable import myleaf

private final class InMemorySecretStore: SecretStoring {
    private var storage: [String: String] = [:]

    func string(for account: String) -> String? {
        storage[account]
    }

    @discardableResult
    func set(_ value: String?, for account: String) -> Bool {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            storage.removeValue(forKey: account)
        } else {
            storage[account] = trimmed
        }
        return true
    }
}

private final class InMemoryKeyValueStore: KeyValueStoring {
    private var storage: [String: Any] = [:]

    func string(forKey defaultName: String) -> String? {
        storage[defaultName] as? String
    }

    func stringArray(forKey defaultName: String) -> [String]? {
        storage[defaultName] as? [String]
    }

    func bool(forKey defaultName: String) -> Bool {
        (storage[defaultName] as? Bool) ?? false
    }

    func object(forKey defaultName: String) -> Any? {
        storage[defaultName]
    }

    func set(_ value: Any?, forKey defaultName: String) {
        if let value {
            storage[defaultName] = value
        } else {
            storage.removeValue(forKey: defaultName)
        }
    }

    func removeObject(forKey defaultName: String) {
        storage.removeValue(forKey: defaultName)
    }
}

@MainActor
private final class MockFileDialogService: FileDialogServicing {
    var openResult: URL?
    var saveResult: URL?
    private(set) var lastOpenExtensions: [String]?
    private(set) var lastSaveExtensions: [String]?
    private(set) var lastSuggestedName: String?

    func chooseOpenFile(allowedExtensions: [String]) -> URL? {
        lastOpenExtensions = allowedExtensions
        return openResult
    }

    func chooseSaveDestination(allowedExtensions: [String], suggestedName: String) -> URL? {
        lastSaveExtensions = allowedExtensions
        lastSuggestedName = suggestedName
        return saveResult
    }
}

private struct MockAssistantBackend: AssistantBackend {
    let reply: String

    func complete(systemPrompt: String, userPrompt: String) async throws -> String {
        reply
    }
}

struct LaTeXTokenizerTests {
    @Test func tokenizesEnvironmentAndCommands() {
        let source = #"\begin{document} \textbf{Hi} \end{document}"#
        let result = LaTeXTokenizer.tokenize(source)

        let types = result.tokens.map(\.type)
        #expect(types.contains(.environmentKeyword))
        #expect(types.contains(.command))
        #expect(types.contains(.argumentBrace))

        let ns = source as NSString
        let envTokens = result.tokens.filter { $0.type == .environmentKeyword }.map { ns.substring(with: $0.range) }
        #expect(envTokens == [#"\begin"#, #"\end"#])
    }

    @Test func capturesMathContentAndIgnoresTokensInsideComments() {
        let source = """
        $x + 1$ % \\textbf{ignored} $notmath$
        \\% \\emph{real}
        \\\\% comment after escaped backslash
        """
        let result = LaTeXTokenizer.tokenize(source)
        let ns = source as NSString

        let mathTexts = result.mathContentRanges.map { ns.substring(with: $0) }
        #expect(mathTexts == ["x + 1"])

        let commandTexts = result.tokens.filter { $0.type == .command }.map { ns.substring(with: $0.range) }
        #expect(commandTexts.contains(#"\emph"#))
        #expect(!commandTexts.contains(#"\textbf"#))

        let comments = result.commentRanges.map { ns.substring(with: $0) }
        #expect(comments.count == 2)
        #expect(comments[0].hasPrefix("%"))
        #expect(comments[1] == "% comment after escaped backslash")
    }
}

@MainActor
struct DecoupledServicesTests {
    @Test func assistantSettingsUsesInjectedSecretAndKeyValueStores() {
        let secrets = InMemorySecretStore()
        _ = secrets.set("sk-from-memory", for: "assistant.deepseek.apiKey")
        let prefs = InMemoryKeyValueStore()

        let settings = AssistantSettings(secretStore: secrets, defaults: prefs)
        settings.baseURL = "https://example.com/v1"
        settings.model = "custom-model"
        settings.hoverEnabled = false
        settings.piPath = "/custom/pi"

        settings.loadAPIKeyIfNeeded()
        #expect(settings.apiKey == "sk-from-memory")
        #expect(prefs.string(forKey: "assistantBaseURL") == "https://example.com/v1")
        #expect(prefs.string(forKey: "assistantModel") == "custom-model")
        #expect(prefs.bool(forKey: "assistantHoverEnabled") == false)
        #expect(prefs.string(forKey: "assistantPiPath") == "/custom/pi")

        settings.apiKey = "sk-updated"
        #expect(secrets.string(for: "assistant.deepseek.apiKey") == "sk-updated")
    }

    @Test func projectHistoryManagerUsesInjectedKeyValueStore() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-history-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileA = dir.appendingPathComponent("a.tex")
        try "A".write(to: fileA, atomically: true, encoding: .utf8)

        let store = InMemoryKeyValueStore()
        let manager = ProjectHistoryManager(store: store)
        #expect(manager.isAutoSaveEnabled == true)

        manager.isAutoSaveEnabled = false
        #expect(manager.isAutoSaveEnabled == false)
        #expect(store.bool(forKey: "autoSaveEnabled") == false)

        manager.recordProject(fileA)
        #expect(manager.recentProjects.map(\.path) == [fileA.path])

        manager.removeProject(fileA)
        #expect(manager.recentProjects.isEmpty)
    }

    @Test func editorViewModelUsesInjectedFileDialogService() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-dialog-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let texFile = dir.appendingPathComponent("paper.tex")
        try #"\documentclass{article}\begin{document}Hello\end{document}"#.write(to: texFile, atomically: true, encoding: .utf8)

        let savedFile = dir.appendingPathComponent("saved.tex")
        let dialog = MockFileDialogService()
        dialog.openResult = texFile
        dialog.saveResult = savedFile

        let vm = EditorViewModel(fileDialogService: dialog, restoreLastProject: false)
        vm.openDocument()
        #expect(dialog.lastOpenExtensions == ["tex"])
        #expect(vm.document.fileURL?.path == texFile.path)
        #expect(vm.document.sourceText.contains("Hello"))

        vm.document.sourceText = "Updated"
        vm.saveDocumentAs()
        #expect(dialog.lastSaveExtensions == ["tex"])
        #expect(dialog.lastSuggestedName == "paper.tex")
        #expect(vm.document.fileURL?.path == savedFile.path)
        #expect(try String(contentsOf: savedFile, encoding: .utf8) == "Updated")
    }

    @Test func literatureAssistantModelUsesInjectedBackendProvider() async {
        let model = LiteratureAssistantModel(backendProvider: {
            .success(MockAssistantBackend(reply: "mock answer"))
        })

        model.run("summarize", documentContext: "paper text")
        for _ in 0..<50 where model.isRunning {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        #expect(model.isRunning == false)
        #expect(model.errorMessage == nil)
        #expect(model.answer == "mock answer")
    }

    @Test func appPathsProduceNonEmptyMyleafDirectories() {
        #expect(AppPaths.appSupportDirectory.lastPathComponent == "myleaf")
        #expect(AppPaths.managedBinDirectory.lastPathComponent == "bin")
        #expect(AppPaths.pdfCacheDirectory.lastPathComponent == "pdfs")
        #expect(AppPaths.logsDirectory.lastPathComponent == "myleaf")
    }
}
