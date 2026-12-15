import SwiftUI

// MARK: - FocusedValue for EditorViewModel

struct FocusedEditorViewModelKey: FocusedValueKey {
    typealias Value = EditorViewModel
}

extension FocusedValues {
    var editorViewModel: EditorViewModel? {
        get { self[FocusedEditorViewModelKey.self] }
        set { self[FocusedEditorViewModelKey.self] = newValue }
    }
}

struct FocusedWorkspaceKey: FocusedValueKey {
    typealias Value = WorkspaceModel
}

extension FocusedValues {
    var workspace: WorkspaceModel? {
        get { self[FocusedWorkspaceKey.self] }
        set { self[FocusedWorkspaceKey.self] = newValue }
    }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// myleaf restores the last project itself through ProjectHistoryManager.
    /// Disable AppKit's automatic window restoration: otherwise an old
    /// NSTextView buffer can reappear on launch out of sync with the view
    /// model (observed as an "Untitled" window containing a previously used
    /// template after the saved application state was restored).
    func applicationShouldSaveSecureApplicationState(_ app: NSApplication) -> Bool {
        false
    }

    func applicationShouldRestoreSecureApplicationState(_ app: NSApplication) -> Bool {
        false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.async {
            NSApp.windows.forEach(Self.ensureWindowIsVisible)
        }

        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let window = notification.object as? NSWindow else { return }
            Self.ensureWindowIsVisible(window)
        }
    }

    /// A saved window frame can put the window fully or mostly off-screen
    /// (e.g. after changing display resolution). Recenter it in that case.
    private static func ensureWindowIsVisible(_ window: NSWindow) {
        guard window.isVisible, !window.isSheet, window.sheetParent == nil else { return }
        guard let screen = window.screen ?? NSScreen.main else { return }

        let visible = screen.visibleFrame
        let frame = window.frame
        let intersection = visible.intersection(frame)

        if intersection.width < 80 || intersection.height < 80 {
            let size = NSSize(
                width: min(frame.width, visible.width - 40),
                height: min(frame.height, visible.height - 40)
            )
            let origin = NSPoint(
                x: visible.midX - size.width / 2,
                y: visible.midY - size.height / 2
            )
            window.setFrame(NSRect(origin: origin, size: size), display: true)
        } else if !visible.contains(frame) {
            var clamped = frame
            clamped.size.width = min(frame.width, visible.width)
            clamped.size.height = min(frame.height, visible.height)
            clamped.origin.x = min(max(frame.origin.x, visible.minX), visible.maxX - clamped.width)
            clamped.origin.y = min(max(frame.origin.y, visible.minY), visible.maxY - clamped.height)
            window.setFrame(clamped, display: true)
        }
    }
}

// MARK: - App

@main
struct myleafApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @FocusedValue(\.editorViewModel) var viewModel
    @FocusedValue(\.workspace) var workspace

    init() {
        LaunchMetrics.mark("app.init")
        AntiDebug.apply()
        MemoryMonitor.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            // File menu
            CommandGroup(replacing: .newItem) {
                Button("New Tab") {
                    workspace?.newTab()
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("New Document") {
                    viewModel?.newDocument()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New from Template...") {
                    viewModel?.newFromTemplate()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Divider()

                Button("Open...") {
                    viewModel?.openDocument()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Open PDF...") {
                    viewModel?.openPDFDocument()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Divider()

                Button("Close Tab") {
                    workspace?.closeActiveTab()
                }
                .keyboardShortcut("w", modifiers: .command)
                .disabled(workspace == nil)

                Button("Reopen Closed Tab") {
                    workspace?.reopenClosedTab()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(workspace?.closedTabs.isEmpty ?? true)

                Divider()

                Button("Save") {
                    viewModel?.saveDocument()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled((viewModel?.showWelcome ?? true) || (viewModel?.isPDFReaderMode ?? false))

                Button("Save As...") {
                    viewModel?.saveDocumentAs()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled((viewModel?.showWelcome ?? true) || (viewModel?.isPDFReaderMode ?? false))

                Divider()

                Button("Export PDF...") {
                    viewModel?.exportPDF()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel?.pdfDocument == nil || (viewModel?.isPDFReaderMode ?? false))

                Button("Export Word...") {
                    viewModel?.exportWord()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled((viewModel?.showWelcome ?? true) || (viewModel?.isPDFReaderMode ?? false))
            }

            // Edit menu: find in the editor or in the PDF preview.
            CommandGroup(after: .pasteboard) {
                Divider()

                Button("Find in Editor...") {
                    viewModel?.findInEditor()
                }
                .keyboardShortcut("f", modifiers: .command)
                .disabled((viewModel?.showWelcome ?? true) || (viewModel?.isPDFReaderMode ?? false))

                Button("Find in PDF...") {
                    viewModel?.findInPDF()
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(viewModel?.displayedPDFDocument == nil)
            }

            // Tabs menu
            CommandMenu("Tabs") {
                Button("Next Tab") {
                    workspace?.nextTab()
                }
                .keyboardShortcut(.init("\t"), modifiers: .control)
                .disabled(workspace == nil)

                Button("Previous Tab") {
                    workspace?.previousTab()
                }
                .keyboardShortcut(.init("\t"), modifiers: [.control, .shift])
                .disabled(workspace == nil)

                Divider()

                ForEach(1...8, id: \.self) { index in
                    Button("Tab \(index)") {
                        workspace?.selectTab(at: index - 1)
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String(index))), modifiers: .command)
                    .disabled(workspace == nil)
                }

                Button("Last Tab") {
                    workspace?.selectLastTab()
                }
                .keyboardShortcut("9", modifiers: .command)
                .disabled(workspace == nil)
            }

            // Build menu
            CommandMenu("Build") {
                Button("Compile") {
                    viewModel?.compile()
                }
                .keyboardShortcut("b", modifiers: .command)
                .disabled(viewModel?.isCompiling == true || (viewModel?.showWelcome ?? true) || (viewModel?.isPDFReaderMode ?? false))

                Button("Show Build Log") {
                    viewModel?.showBuildLogPanel()
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(viewModel?.lastBuildLog == nil || (viewModel?.showWelcome ?? true) || (viewModel?.isPDFReaderMode ?? false))
            }

            // myleaf menu > Settings
            CommandGroup(after: .appSettings) {
                Button("Settings...") {
                    viewModel?.showSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
