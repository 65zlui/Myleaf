import SwiftUI
import AppKit

// MARK: - SwiftUI Bridge

/// A syntax-highlighted LaTeX editor backed by NSTextView inside NSScrollView.
struct LaTeXEditorView: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat = 13
    /// Incremented by the view model to ask for the find bar. Using a trigger
    /// instead of the responder chain means ⌘F works even when the editor is
    /// not the current first responder.
    var findRequest: Int = 0

    func makeNSView(context: Context) -> NSScrollView {
        // Create scroll view
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false

        // Create text view
        let textView = LaTeXTextView()
        textView.delegate = context.coordinator
        textView.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.string = text
        textView.isRichText = false
        textView.allowsUndo = true
        textView.typingAttributes = [
            .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: NSColor.textColor
        ]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        // Lay out only the visible portions of large documents instead of the
        // whole text container up front, keeping glyph cache memory bounded.
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.textContainer?.containerSize = NSSize(
            width: scrollView.contentSize.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainerInset = NSSize(width: 8, height: 10)
        textView.usesRuler = false
        textView.usesInspectorBar = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.backgroundColor = .clear
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true

        scrollView.documentView = textView

        context.coordinator.textView = textView
        context.coordinator.parent = self
        context.coordinator.lastFindRequest = findRequest

        // Re-color tokens when the user switches between light and dark mode.
        textView.appearanceDidChange = { [weak coordinator = context.coordinator] in
            coordinator?.applyHighlighting()
        }

        context.coordinator.applyHighlighting()
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? LaTeXTextView else { return }
        context.coordinator.parent = self

        if findRequest != context.coordinator.lastFindRequest {
            context.coordinator.lastFindRequest = findRequest
            context.coordinator.showFindBar()
        }

        guard textView.string != text else { return }
        context.coordinator.updateTextWithoutResettingCursor(text)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: LaTeXEditorView
        weak var textView: LaTeXTextView?
        var lastFindRequest = 0
        private var isUpdatingProgrammatically = false
        private var highlightTask: Task<Void, Never>?

        init(_ parent: LaTeXEditorView) {
            self.parent = parent
        }

        deinit {
            highlightTask?.cancel()
            print("[Deinit] LaTeXEditorView.Coordinator")
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdatingProgrammatically, let textView = textView else { return }
            parent.text = textView.string
            // Debounce highlighting so typing does not re-highlight the whole
            // document on every keystroke.
            scheduleHighlighting()
        }

        private func scheduleHighlighting() {
            highlightTask?.cancel()
            highlightTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled, let self else { return }
                self.applyHighlighting()
            }
        }

        func updateTextWithoutResettingCursor(_ newText: String) {
            guard let textView = textView else { return }
            highlightTask?.cancel()
            isUpdatingProgrammatically = true
            defer { isUpdatingProgrammatically = false }

            let selectedRange = textView.selectedRange()
            let scrollOrigin = textView.enclosingScrollView?.contentView.bounds.origin

            textView.string = newText

            let clampedLocation = min(selectedRange.location, newText.utf16.count)
            let clampedLength = min(selectedRange.length, newText.utf16.count - clampedLocation)
            textView.setSelectedRange(NSRange(location: clampedLocation, length: clampedLength))

            applyHighlighting()

            // Restore the scroll position after replacing the whole string.
            if let scrollView = textView.enclosingScrollView, let origin = scrollOrigin {
                textView.layoutManager?.ensureLayout(for: textView.textContainer!)
                scrollView.contentView.scroll(to: origin)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }

        /// Makes the editor first responder and opens NSTextView's native find
        /// bar (`usesFindBar`), which provides incremental search, next/previous,
        /// match highlighting and replace.
        func showFindBar() {
            guard let textView else { return }
            textView.window?.makeFirstResponder(textView)
            let item = NSMenuItem()
            item.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
            textView.performFindPanelAction(item)
        }

        func applyHighlighting() {
            // Never rewrite attributes while an input method (e.g. Pinyin) has
            // marked text: changing the storage and resetting the selection
            // mid-composition drops or duplicates characters. Highlighting
            // resumes on the first keystroke after the text is committed.
            guard let textView = textView, !textView.hasMarkedText() else { return }
            let source = textView.string
            let isDark = textView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let baseFont = NSFont.monospacedSystemFont(ofSize: parent.fontSize, weight: .regular)
            let highlighter = LaTeXSyntaxHighlighter(font: baseFont, isDark: isDark)

            let selectedRange = textView.selectedRange()
            let attributed = highlighter.highlightedString(from: source)

            let storage = textView.textStorage!
            let fullRange = NSRange(location: 0, length: storage.length)

            storage.beginEditing()

            // 1. Reset foregroundColor only — never touch font globally, which
            //    would cause NSLayoutManager to recalculate every glyph metric.
            storage.removeAttribute(.foregroundColor, range: fullRange)

            // 2. Apply foregroundColor from the highlighted attributed string.
            attributed.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: attributed.length), options: []) { value, range, _ in
                if let color = value {
                    storage.addAttribute(.foregroundColor, value: color, range: range)
                }
            }

            // 3. Apply font ONLY where it differs from the base monospaced font
            //    (i.e. bold for \commands and \begin/\end). This avoids touching
            //    the majority of ranges and prevents layout thrashing.
            attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length), options: []) { value, range, _ in
                guard let attrFont = value as? NSFont else { return }
                let currentFont = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
                if !attrFont.isEqual(baseFont) {
                    if currentFont != attrFont {
                        storage.addAttribute(.font, value: attrFont, range: range)
                    }
                } else if let currentFont, !currentFont.isEqual(baseFont) {
                    // Clear stale bold left behind when a token stops being a command.
                    storage.addAttribute(.font, value: baseFont, range: range)
                }
            }

            storage.endEditing()

            // Keep newly typed text in the neutral base style; it is recolored
            // on the next keystroke anyway.
            textView.typingAttributes = [
                .font: baseFont,
                .foregroundColor: LaTeXTokenType.text.color(isDark: isDark)
            ]

            textView.setSelectedRange(selectedRange)
        }
    }
}

// MARK: - Custom NSTextView

class LaTeXTextView: NSTextView {
    /// Called when the effective appearance (light/dark) changes.
    var appearanceDidChange: (() -> Void)?

    deinit {
        print("[Deinit] LaTeXTextView")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        appearanceDidChange?()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // NSTextView keeps an unlimited undo history by default, which retains
        // many full snapshots of large documents. 100 levels is plenty for an
        // editor while bounding memory growth.
        undoManager?.levelsOfUndo = 100
    }

    override var isAutomaticQuoteSubstitutionEnabled: Bool {
        get { false }
        set { }
    }
    override var isAutomaticDashSubstitutionEnabled: Bool {
        get { false }
        set { }
    }
}
