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
    /// Bumped whenever the backing document changes so undo history is cleared.
    var documentVersion: Int = 0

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
        context.coordinator.lastDocumentVersion = documentVersion
        context.coordinator.observeScrolling(of: scrollView)

        // Re-color tokens when the user switches between light and dark mode.
        textView.appearanceDidChange = { [weak coordinator = context.coordinator] in
            coordinator?.handleAppearanceChange()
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

        if documentVersion != context.coordinator.lastDocumentVersion {
            context.coordinator.lastDocumentVersion = documentVersion
            textView.undoManager?.removeAllActions()
            if textView.string != text {
                context.coordinator.updateTextWithoutResettingCursor(text)
            }
            textView.undoManager?.removeAllActions()
            return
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
        var lastDocumentVersion = 0
        private var isUpdatingProgrammatically = false
        private var highlightTask: Task<Void, Never>?
        private var boundsObserver: NSObjectProtocol?
        private var lastHighlightRange: NSRange?
        private var lastHighlightSnippetHash: Int?
        private var lastHighlightSnippetLength: Int?
        private var lastHighlightIsDark: Bool?
        private var lastHighlightFontSize: CGFloat?

        init(_ parent: LaTeXEditorView) {
            self.parent = parent
        }

        deinit {
            highlightTask?.cancel()
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
            print("[Deinit] LaTeXEditorView.Coordinator")
        }

        /// Re-highlight the visible region when the user scrolls.
        func observeScrolling(of scrollView: NSScrollView) {
            scrollView.contentView.postsBoundsChangedNotifications = true
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.scheduleHighlighting(delayNanoseconds: 80_000_000)
                }
            }
        }

        private func invalidateHighlightCache() {
            lastHighlightRange = nil
            lastHighlightSnippetHash = nil
            lastHighlightSnippetLength = nil
            lastHighlightIsDark = nil
            lastHighlightFontSize = nil
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdatingProgrammatically, let textView = textView else { return }
            invalidateHighlightCache()
            parent.text = textView.string
            // Debounce highlighting so typing does not re-highlight the whole
            // document on every keystroke.
            scheduleHighlighting(delayNanoseconds: 150_000_000)
        }

        private func scheduleHighlighting(delayNanoseconds: UInt64 = 150_000_000) {
            highlightTask?.cancel()
            highlightTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: delayNanoseconds)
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
            invalidateHighlightCache()

            let clampedLocation = min(selectedRange.location, newText.utf16.count)
            let clampedLength = min(selectedRange.length, newText.utf16.count - clampedLocation)
            textView.setSelectedRange(NSRange(location: clampedLocation, length: clampedLength))

            applyHighlighting()

            // Restore the scroll position after replacing the whole string.
            if let scrollView = textView.enclosingScrollView, let origin = scrollOrigin {
                if let layoutManager = textView.layoutManager, let container = textView.textContainer {
                    layoutManager.ensureLayout(forBoundingRect: textView.visibleRect, in: container)
                }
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

        /// Clears stale static foreground colors outside the visible range on
        /// light/dark switches before re-highlighting the visible snippet.
        func handleAppearanceChange() {
            invalidateHighlightCache()
            if let storage = textView?.textStorage, storage.length > 0 {
                let fullRange = NSRange(location: 0, length: storage.length)
                storage.beginEditing()
                storage.addAttribute(.foregroundColor, value: NSColor.textColor, range: fullRange)
                storage.endEditing()
            }
            applyHighlighting()
        }

        func applyHighlighting() {
            // Never rewrite attributes while an input method (e.g. Pinyin) has
            // marked text: changing the storage and resetting the selection
            // mid-composition drops or duplicates characters. Highlighting
            // resumes on the first keystroke after the text is committed.
            guard let textView = textView, !textView.hasMarkedText() else { return }
            guard let storage = textView.textStorage else { return }
            let text = storage.mutableString
            guard let targetRange = visibleHighlightRange(in: textView, text: text) else { return }

            let isDark = textView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let baseFont = NSFont.monospacedSystemFont(ofSize: parent.fontSize, weight: .regular)
            autoreleasepool {
                let snippet = text.substring(with: targetRange)
                let snippetHash = snippet.hashValue
                let snippetLength = snippet.utf16.count

                // Skip regex tokenization and NSAttributedString churn when scrolling
                // stays inside the exact same unchanged paragraph and theme.
                if lastHighlightRange == targetRange,
                   lastHighlightSnippetHash == snippetHash,
                   lastHighlightSnippetLength == snippetLength,
                   lastHighlightIsDark == isDark,
                   lastHighlightFontSize == parent.fontSize {
                    return
                }
                lastHighlightRange = targetRange
                lastHighlightSnippetHash = snippetHash
                lastHighlightSnippetLength = snippetLength
                lastHighlightIsDark = isDark
                lastHighlightFontSize = parent.fontSize

                let highlighter = LaTeXSyntaxHighlighter(font: baseFont, isDark: isDark)

                let selectedRange = textView.selectedRange()
                let attributed = highlighter.highlightedString(from: snippet)
                let attributedRange = NSRange(location: 0, length: attributed.length)

                storage.beginEditing()

                // 1. Reset foreground color and the base font only on the visible
                //    range we are about to recolor.
                storage.removeAttribute(.foregroundColor, range: targetRange)
                storage.addAttribute(.font, value: baseFont, range: targetRange)

                // 2. Apply foregroundColor from the highlighted snippet.
                attributed.enumerateAttribute(.foregroundColor, in: attributedRange, options: []) { value, range, _ in
                    if let color = value {
                        let adjusted = NSRange(location: targetRange.location + range.location, length: range.length)
                        storage.addAttribute(.foregroundColor, value: color, range: adjusted)
                    }
                }

                // 3. Apply bold font where it differs from the base monospaced font.
                attributed.enumerateAttribute(.font, in: attributedRange, options: []) { value, range, _ in
                    guard let attrFont = value as? NSFont, !attrFont.isEqual(baseFont) else { return }
                    let adjusted = NSRange(location: targetRange.location + range.location, length: range.length)
                    storage.addAttribute(.font, value: attrFont, range: adjusted)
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

        /// Returns the visible glyph range expanded to its paragraph (capped at
        /// ~12k UTF-16 units) so large documents are never fully highlighted.
        private func visibleHighlightRange(in textView: NSTextView, text: NSMutableString) -> NSRange? {
            let textLength = text.length
            guard textLength > 0 else { return nil }
            let fullRange = NSRange(location: 0, length: textLength)
            var target = NSRange(location: 0, length: min(textLength, 2000))

            if let layoutManager = textView.layoutManager, let container = textView.textContainer {
                let visibleRect = textView.visibleRect
                if visibleRect.width > 0, visibleRect.height > 0 {
                    layoutManager.ensureLayout(forBoundingRect: visibleRect, in: container)
                    let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: container)
                    let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
                    let clamped = NSIntersectionRange(charRange, fullRange)
                    if clamped.length > 0 {
                        target = NSRange(location: clamped.location, length: max(1, clamped.length))
                    }
                }
            }

            let paragraph = text.paragraphRange(for: target)
            if paragraph.length <= 12_000 {
                return NSIntersectionRange(paragraph, fullRange)
            }
            let pad = 600
            let start = max(0, target.location - pad)
            let end = min(textLength, NSMaxRange(target) + pad)
            let length = min(end - start, 12_000)
            let rawRange = NSRange(location: start, length: max(1, length))
            return NSIntersectionRange(text.rangeOfComposedCharacterSequences(for: rawRange), fullRange)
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
