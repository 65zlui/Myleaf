import Testing
import Foundation
@testable import myleaf

struct PDFExportWriteTests {

    @Test func copiesCachedFileToDestination() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-export-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let source = directory.appendingPathComponent("cached.pdf")
        let destination = directory.appendingPathComponent("export.pdf")
        let data = Data("%PDF-1.7 cached content".utf8)
        try data.write(to: source)

        try ExportService.writePDF(from: source, fallback: nil, to: destination)
        #expect(try Data(contentsOf: destination) == data)
    }

    @Test func replacesExistingDestination() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("myleaf-export-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let source = directory.appendingPathComponent("cached.pdf")
        let destination = directory.appendingPathComponent("export.pdf")
        try Data("new".utf8).write(to: source)
        try Data("old".utf8).write(to: destination)

        try ExportService.writePDF(from: source, fallback: nil, to: destination)
        #expect(try String(contentsOf: destination, encoding: .utf8) == "new")
    }
}

@MainActor
struct MemoryPressureTests {

    @Test func notificationClearsViewModelCaches() async throws {
        let viewModel = EditorViewModel()
        viewModel.lastBuildLog = "cached build log"
        viewModel.lastBuildLogFile = URL(fileURLWithPath: "/tmp/build.log")

        NotificationCenter.default.post(
            name: .myleafMemoryPressure,
            object: nil,
            userInfo: ["critical": false]
        )
        try await Task.sleep(nanoseconds: 100_000_000)

        #expect(viewModel.lastBuildLog == nil)
        #expect(viewModel.lastBuildLogFile == nil)
        #expect(viewModel.pdfSearch.matchCount == 0)
        #expect(viewModel.compilationHistory.isEmpty)
    }
}
