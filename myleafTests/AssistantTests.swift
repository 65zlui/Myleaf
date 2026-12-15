import Testing
import Foundation
import PDFKit
import AppKit
@testable import myleaf

private struct StubBackend: AssistantBackend {
    let reply: String
    let error: Error?

    init(reply: String = "", error: Error? = nil) {
        self.reply = reply
        self.error = error
    }

    func complete(systemPrompt: String, userPrompt: String) async throws -> String {
        if let error { throw error }
        return reply
    }
}

struct HoverLookupServiceTests {

    @Test func parsesPlainJSON() {
        let parsed = HoverLookupService.parse(#"{"translation":"你好","role":"定义概念"}"#)
        #expect(parsed.translation == "你好")
        #expect(parsed.role == "定义概念")
    }

    @Test func parsesFencedJSON() {
        let raw = """
        ```json
        {"translation": "译文", "role": "方法步骤"}
        ```
        """
        let parsed = HoverLookupService.parse(raw)
        #expect(parsed.translation == "译文")
        #expect(parsed.role == "方法步骤")
    }

    @Test func fallsBackToRawTextWhenNotJSON() {
        let parsed = HoverLookupService.parse("only raw text")
        #expect(parsed.translation == "only raw text")
        #expect(parsed.role.isEmpty)
    }

    @Test func explainUsesBackendReply() async throws {
        let backend = StubBackend(reply: #"{"translation":"翻译","role":"过渡"}"#)
        let service = HoverLookupService(backend: backend)
        let context = HoverContext(
            passage: "We propose a method.",
            surrounding: "Intro. We propose a method. Results follow.",
            pageNumber: 2,
            documentName: "paper.pdf"
        )
        let result = try await service.explain(context)
        #expect(result.translation == "翻译")
        #expect(result.role == "过渡")
    }
}

struct DeepSeekEndpointTests {

    @Test func appendsChatCompletionsPath() {
        let backend = DeepSeekAPIBackend(
            baseURL: URL(string: "https://api.deepseek.com/v1")!,
            apiKey: "test-key",
            model: "deepseek-chat"
        )
        #expect(backend.endpoint.absoluteString == "https://api.deepseek.com/v1/chat/completions")
    }

    @Test func acceptsFullEndpoint() {
        let backend = DeepSeekAPIBackend(
            baseURL: URL(string: "https://example.com/v1/chat/completions")!,
            apiKey: "test-key",
            model: "custom"
        )
        #expect(backend.endpoint.absoluteString == "https://example.com/v1/chat/completions")
    }
}

struct PiCLIBackendTests {

    @Test func runsConfiguredExecutableAndReturnsOutput() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-pi-stub-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let script = directory.appendingPathComponent("pi")
        let body = """
        #!/bin/sh
        printf 'stub:%s' "$*"
        """
        try body.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        let backend = PiCLIBackend(executablePath: script.path, timeout: 5)
        let output = try await backend.complete(systemPrompt: "sys", userPrompt: "hello")
        #expect(output.contains("--print"))
        #expect(output.contains("--no-session"))
        #expect(output.contains("--no-mcp"))
        #expect(output.contains("--tools web_search"))
        #expect(output.contains("hello"))
    }

    @Test func surfaceNonZeroExitAsError() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-pi-fail-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let script = directory.appendingPathComponent("pi")
        try "#!/bin/sh\necho boom >&2\nexit 3\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        let backend = PiCLIBackend(executablePath: script.path, timeout: 5)
        do {
            _ = try await backend.complete(systemPrompt: "sys", userPrompt: "hello")
            Issue.record("Expected non-zero exit to throw")
        } catch is AssistantError {
            // Expected.
        } catch {
            Issue.record("Expected AssistantError, got \(error)")
        }
    }
}

struct PDFHoverContextTests {

    private func makePDF(text: String) throws -> PDFDocument {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 420, height: 200)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &mediaBox, nil))

        context.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 18),
                .foregroundColor: NSColor.black
            ]
        ).draw(at: NSPoint(x: 20, y: 100))
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
        context.closePDF()

        return try #require(PDFDocument(data: data as Data))
    }

    @Test func extractsPassageAndSurroundingContextAtCharacterPoint() throws {
        let document = try makePDF(text: "Alpha beta gamma. Delta epsilon.")
        let page = try #require(document.page(at: 0))
        let text = try #require(page.string) as NSString
        let index = text.range(of: "beta").location
        #expect(index != NSNotFound)

        let bounds = page.characterBounds(at: index)
        #expect(!bounds.isEmpty)
        let point = NSPoint(x: bounds.midX, y: bounds.midY)

        let hover = try #require(
            PDFPreviewView.Coordinator.hoverContext(in: page, at: point, document: document)
        )
        #expect(hover.passage.contains("beta"))
        #expect(hover.pageNumber == 1)
    }

    @Test func returnsNilForEmptyPoint() throws {
        let document = try makePDF(text: "Alpha beta gamma.")
        let page = try #require(document.page(at: 0))
        let hover = PDFPreviewView.Coordinator.hoverContext(
            in: page,
            at: NSPoint(x: 10, y: 10),
            document: document
        )
        #expect(hover == nil)
    }
}

@MainActor
struct PDFReaderModeTests {

    private func writeTempPDF(text: String) throws -> URL {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 420, height: 200)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &mediaBox, nil))
        context.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 18)])
            .draw(at: NSPoint(x: 20, y: 100))
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
        context.closePDF()

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-reader-\(UUID().uuidString).pdf")
        try (data as Data).write(to: url)
        return url
    }

    @Test func opensAndClosesStandalonePDF() throws {
        let url = try writeTempPDF(text: "Reader mode paper text.")
        defer { try? FileManager.default.removeItem(at: url) }

        let viewModel = EditorViewModel()
        viewModel.newDocument()
        viewModel.loadPDF(url: url)
        #expect(viewModel.isPDFReaderMode)
        #expect(viewModel.displayedPDFDocument != nil)
        #expect(viewModel.windowTitle == url.lastPathComponent)
        #expect(viewModel.assistantDocumentContext.contains("Reader mode"))

        viewModel.closePDFReader()
        #expect(!viewModel.isPDFReaderMode)
        #expect(viewModel.showWelcome == false)
        #expect(viewModel.windowTitle != url.lastPathComponent)
    }

    @Test func closingReaderOpenedFromWelcomeReturnsToWelcome() throws {
        let url = try writeTempPDF(text: "Welcome reader test.")
        defer { try? FileManager.default.removeItem(at: url) }

        let viewModel = EditorViewModel()
        #expect(viewModel.showWelcome)
        viewModel.loadPDF(url: url)
        #expect(viewModel.isPDFReaderMode)
        #expect(!viewModel.showWelcome)

        viewModel.closePDFReader()
        #expect(!viewModel.isPDFReaderMode)
        #expect(viewModel.showWelcome)
    }
}

@MainActor
struct LiteratureAssistantTests {

    @Test func hasThreePresetQueries() {
        #expect(LiteratureAssistantModel.presetQueries.count == 3)
    }

    @Test func cancellingStopsRunningState() {
        let model = LiteratureAssistantModel()
        model.cancel()
        #expect(model.isRunning == false)
    }
}
