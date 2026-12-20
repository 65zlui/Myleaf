import Testing
import Foundation
import PDFKit
import AppKit
@testable import myleaf

private final class RegressionSecretStore: SecretStoring {
    var storage: [String: String] = [:]

    func string(for account: String) -> String? { storage[account] }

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

private final class RegressionKeyValueStore: KeyValueStoring {
    var storage: [String: Any] = [:]
    func string(forKey defaultName: String) -> String? { storage[defaultName] as? String }
    func stringArray(forKey defaultName: String) -> [String]? { storage[defaultName] as? [String] }
    func bool(forKey defaultName: String) -> Bool { (storage[defaultName] as? Bool) ?? false }
    func object(forKey defaultName: String) -> Any? { storage[defaultName] }
    func set(_ value: Any?, forKey defaultName: String) {
        if let value { storage[defaultName] = value } else { storage.removeValue(forKey: defaultName) }
    }
    func removeObject(forKey defaultName: String) { storage.removeValue(forKey: defaultName) }
}

private func makeMinimalPDF(at url: URL) throws {
    let data = NSMutableData()
    var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 200)
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        Issue.record("Failed to create CGContext")
        return
    }
    context.beginPDFPage(nil)
    context.endPDFPage()
    context.closePDF()
    try (data as Data).write(to: url)
}

@MainActor
struct BugFixRegressionTests {

    @Test func restorePDFReaderPreservesUnderlyingDocument() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-restore-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let pdfURL = dir.appendingPathComponent("paper.pdf")
        try makeMinimalPDF(at: pdfURL)

        let vm = EditorViewModel(restoreLastProject: false)
        vm.newDocument()
        vm.document.sourceText = "unsaved tex content"
        vm.loadPDF(url: pdfURL)

        let snapshot = vm.makeSnapshot()
        let restored = EditorViewModel(restoreLastProject: false)
        restored.restore(from: snapshot)

        #expect(restored.isPDFReaderMode == true)
        #expect(restored.document.sourceText == "unsaved tex content")

        restored.closePDFReader()
        #expect(restored.isPDFReaderMode == false)
        #expect(restored.document.sourceText == "unsaved tex content")
        #expect(restored.hasUnsavedChanges == true)
    }

    @Test func loadFileFailureKeepsCurrentDocumentAndSetsError() {
        let vm = EditorViewModel(restoreLastProject: false)
        vm.newDocument()
        vm.document.sourceText = "keep me"

        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("does-not-exist-\(UUID().uuidString).tex")
        vm.loadFile(url: missing)

        #expect(vm.showWelcome == false)
        #expect(vm.document.sourceText == "keep me")
        #expect(vm.errorMessage != nil)
    }

    @Test func documentVersionIncrementsOnDocumentChanges() {
        let vm = EditorViewModel(restoreLastProject: false)
        let v0 = vm.documentVersion
        vm.newDocument()
        #expect(vm.documentVersion > v0)
        let v1 = vm.documentVersion
        vm.applyTemplate(Template(id: "t", name: "T", subtitle: "S", category: .conference, content: "Body"))
        #expect(vm.documentVersion > v1)
    }

    @Test func bibTeXParsesSlashDotPlusKeysAndPreservesPercentLinesInsideFields() throws {
        let bib = """
        % Top-level comment to skip
        @inproceedings{DBLP:conf/chi/Smith+24.a,
          title = {Sample Title},
          abstract = {First line
        % Second line starting with percent
        Third line}
        }
        """
        let entries = try BibTeXParser.parse(bib)
        #expect(entries.count == 1)
        #expect(entries[0].id == "DBLP:conf/chi/Smith+24.a")
        #expect(entries[0].fields["abstract"]?.contains("% Second line starting with percent") == true)
    }

    @Test func assistantSettingsSetBeforeLoadDoesNotReloadOldKey() {
        let secrets = RegressionSecretStore()
        secrets.storage["assistant.deepseek.apiKey"] = "sk-old"
        let prefs = RegressionKeyValueStore()

        let settings = AssistantSettings(secretStore: secrets, defaults: prefs)
        settings.apiKey = "sk-new"
        settings.loadAPIKeyIfNeeded()

        #expect(settings.apiKey == "sk-new")
        #expect(secrets.string(for: "assistant.deepseek.apiKey") == "sk-new")
    }
}
