import SwiftUI
import PDFKit

struct ContentView: View {
    @State private var workspace = WorkspaceModel()

    var body: some View {
        VStack(spacing: 0) {
            DocumentTabBar(workspace: workspace)
            Divider()
            TabContentView(viewModel: workspace.activeTab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 500)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Scene-level values so File > Settings and File > New Tab work even
        // when the welcome screen has no focused view.
        .focusedSceneValue(\.editorViewModel, workspace.activeTab)
        .focusedSceneValue(\.workspace, workspace)
        .onAppear {
            LaunchMetrics.mark("firstWindow")
        }
    }
}

struct TabContentView: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        Group {
            if viewModel.isPDFReaderMode {
                pdfReaderContent
            } else if viewModel.showWelcome {
                WelcomeView(
                    onBlankDocument: {
                        viewModel.newDocument()
                    },
                    onSelectTemplate: {
                        // Keep the welcome screen until a template is actually
                        // chosen: cancelling the picker must not drop the user
                        // into an empty "Untitled" editor.
                        viewModel.showTemplatePicker = true
                    },
                    onOpenFile: {
                        viewModel.openDocument()
                    },
                    onOpenPDF: {
                        viewModel.openPDFDocument()
                    }
                )
            } else {
                editorContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Keep the window toolbar and navigation title mounted for every tab
        // state so the titlebar height never changes when switching tabs.
        .toolbar {
            toolbarContent
        }
        .navigationTitle(viewModel.windowTitle)
        .task(id: viewModel.id) {
            viewModel.start()
        }
        .sheet(isPresented: $viewModel.showTemplatePicker) {
            TemplatePicker { template in
                // applyTemplate leaves the welcome screen itself.
                viewModel.applyTemplate(template)
            }
        }
        .sheet(isPresented: $viewModel.showSettings) {
            SettingsView(
                toolManager: viewModel.toolManager,
                historyManager: viewModel.historyManager,
                viewModel: viewModel,
                assistantSettings: viewModel.assistantSettings,
                onAutoSaveToggled: { viewModel.startAutoSaveIfNeeded() },
                onTectonicInstall: { viewModel.installTectonic() },
                onPandocInstall: { viewModel.installPandoc() },
                onUninstallComplete: { viewModel.onToolUninstalled() }
            )
        }
        .sheet(isPresented: $viewModel.showBibTeXImport) {
            BibTeXImportView(onInsertCitation: { entries in
                viewModel.insertCitations(entries)
            })
        }
        .sheet(isPresented: $viewModel.showBuildLog) {
            BuildLogView(
                log: viewModel.lastBuildLog ?? "",
                logFile: viewModel.lastBuildLogFile
            )
        }
        .sheet(isPresented: $viewModel.showAssistant) {
            LiteratureAssistantView(
                model: viewModel.literatureAssistant,
                documentContext: { viewModel.assistantDocumentContext }
            )
        }
    }

    // MARK: - Editor Content

    private var editorContent: some View {
        VStack(spacing: 0) {
            // Compiler not found banner with install option
            if case .notFound = viewModel.compilerStatus {
                compilerNotFoundBanner
            }

            // Tectonic installing progress
            if viewModel.installer.isInstalling {
                installProgressBanner(
                    progress: viewModel.installer.progress,
                    message: viewModel.installer.statusMessage
                )
            }

            // Pandoc installing progress
            if viewModel.isInstallingPandoc {
                installProgressBanner(
                    progress: viewModel.pandocInstallProgress,
                    message: viewModel.pandocInstallStatus
                )
            }

            // Main split view
            PlatformSplitView {
                // Left: LaTeX editor with syntax highlighting
                LaTeXEditorView(
                    text: $viewModel.document.sourceText,
                    findRequest: viewModel.editorFindRequest,
                    documentVersion: viewModel.documentVersion
                )
                .id(viewModel.id)
                .frame(minWidth: 300)
            } trailing: {
                // Right: PDF preview
                pdfPane
                    .frame(minWidth: 300)
            }

            // Error panel
            if let error = viewModel.errorMessage {
                errorPanel(error)
            }
        }
    }

    // MARK: - Standalone PDF Reader

    private var pdfReaderContent: some View {
        VStack(spacing: 0) {
            pdfPane
            if let error = viewModel.errorMessage {
                errorPanel(error)
            }
        }
    }

    private var pdfPane: some View {
        GeometryReader { geometry in
            ZStack {
                if let pdf = viewModel.displayedPDFDocument {
                    PDFPreviewView(
                        pdfDocument: pdf,
                        searchState: viewModel.pdfSearch,
                        onHover: { context in
                            if let context {
                                viewModel.requestHoverExplanation(for: context)
                            } else {
                                viewModel.clearHoverExplanation()
                            }
                        }
                    )
                    .id(viewModel.id)
                } else {
                    placeholderView
                }

                if let passage = viewModel.hoverPassage,
                   viewModel.isHoverLoading || viewModel.hoverExplanation != nil || viewModel.hoverError != nil {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            HoverExplanationCard(
                                passage: passage,
                                explanation: viewModel.hoverExplanation,
                                isLoading: viewModel.isHoverLoading,
                                errorMessage: viewModel.hoverError,
                                onClose: { viewModel.clearHoverExplanation() }
                            )
                            .frame(width: hoverCardWidth(for: geometry.size))
                        }
                    }
                    .padding(8)
                }

                if viewModel.pdfSearch.isPresented {
                    VStack {
                        HStack {
                            Spacer()
                            PDFSearchBar(state: viewModel.pdfSearch)
                        }
                        Spacer()
                    }
                    .padding(8)
                }

                if viewModel.isCompiling {
                    ProgressView(viewModel.compilationPhase.isEmpty ? "Compiling..." : viewModel.compilationPhase)
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    /// Grows the hover explanation card with the PDF pane, bounded so it
    /// stays readable and never overflows the pane.
    private func hoverCardWidth(for size: CGSize) -> CGFloat {
        let available = max(240, size.width - 24)
        let preferred = max(340, min(size.width * 0.42, 760))
        return min(preferred, available)
    }

    // MARK: - Subviews

    private var placeholderView: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Press \u{2318}B to compile")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.myleafControlBackground)
    }

    private var compilerNotFoundBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("No LaTeX engine found.")
                .font(.callout)

            Button("Install Tectonic") {
                viewModel.installTectonic()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Spacer()

            Text("Or install MacTeX manually")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.1))
    }

    private func installProgressBanner(progress: Double, message: String) -> some View {
        HStack(spacing: 12) {
            ProgressView(value: progress)
                .frame(width: 120)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.08))
    }

    private func errorPanel(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                Text("Error")
                    .font(.headline)
                Spacer()

                // If pandoc not found, show install button (shell-free check safe on main thread)
                if error.contains("Pandoc") && !viewModel.exportService.hasKnownPandocBinary {
                    Button("Install Pandoc") {
                        viewModel.errorMessage = nil
                        viewModel.installPandoc()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                if viewModel.lastBuildLog != nil {
                    Button("Show Log") {
                        viewModel.showBuildLogPanel()
                    }
                    .buttonStyle(.borderless)
                }

                Button("Dismiss") {
                    viewModel.errorMessage = nil
                }
                .buttonStyle(.borderless)
            }
            ScrollView {
                Text(error)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 120)
        }
        .padding(8)
        .background(Color.red.opacity(0.08))
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if viewModel.isPDFReaderMode {
                Button(action: { viewModel.closePDFReader() }) {
                    Label("Close PDF", systemImage: "xmark")
                }
                .help("Close the PDF and return to the editor")
            }

            Button(action: { viewModel.compile() }) {
                Label("Compile", systemImage: "hammer.fill")
            }
            .disabled(viewModel.isCompiling || viewModel.compilerStatus == .notFound || viewModel.showWelcome || viewModel.isPDFReaderMode)
            .help("Compile LaTeX (\u{2318}B)")

            Button(action: { viewModel.findInPDF() }) {
                Label("Find in PDF", systemImage: "magnifyingglass")
            }
            .disabled(viewModel.displayedPDFDocument == nil)
            .help("Search the PDF preview (\u{21e7}\u{2318}F)")

            Button(action: { viewModel.showBuildLogPanel() }) {
                Label("Build Log", systemImage: "doc.text.magnifyingglass")
            }
            .disabled(viewModel.lastBuildLog == nil)
            .help("Show the last LaTeX build log")

            Menu {
                Button(action: { viewModel.exportPDF() }) {
                    Label("Export PDF...", systemImage: "doc.fill")
                }
                .disabled(viewModel.pdfDocument == nil || viewModel.isPDFReaderMode)

                Button(action: { viewModel.exportWord() }) {
                    Label("Export Word...", systemImage: "doc.richtext.fill")
                }
                .disabled(viewModel.showWelcome || viewModel.isPDFReaderMode)
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .disabled(viewModel.showWelcome || viewModel.isPDFReaderMode)
            .help("Export document")

            Button(action: { viewModel.showBibTeXImportSheet() }) {
                Label("Import BibTeX", systemImage: "book.fill")
            }
            .disabled(viewModel.showWelcome || viewModel.isPDFReaderMode)
            .help("Import BibTeX citations")

            Button(action: { viewModel.showAssistant = true }) {
                Label("Literature Assistant", systemImage: "sparkles")
            }
            .help("Search literature and the web with the assistant")

            statusIndicator
        }
    }

    @ViewBuilder
    private var statusIndicator: some View {
        switch viewModel.compilerStatus {
        case .checking:
            ProgressView()
                .controlSize(.small)
        case .ready(let engine):
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .help("\(engine.versionDescription) ready")
        case .notFound:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
                .help("No LaTeX engine found")
        }
    }
}

#Preview {
    ContentView()
}
