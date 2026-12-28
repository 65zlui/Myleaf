import SwiftUI
import PDFKit

struct PDFPreviewView: NSViewRepresentable {
    let pdfDocument: PDFDocument?
    var searchState: PDFSearchState?
    var onHover: ((HoverContext?) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = HoverPDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        let coordinator = context.coordinator
        coordinator.pdfView = pdfView
        coordinator.onHover = onHover
        coordinator.searchState = searchState
        pdfView.onMouseMoved = { [weak coordinator] point in
            coordinator?.handleMouseMove(at: point)
        }
        pdfView.onMouseExited = { [weak coordinator] in
            coordinator?.handleMouseExit()
        }
        searchState?.attach(pdfView)
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        context.coordinator.onHover = onHover
        context.coordinator.searchState = searchState
        // Only touch the document when it actually changed. Re-assigning the
        // same document on unrelated SwiftUI updates would drop search
        // highlights and reset the scroll position while typing.
        if pdfView.document !== pdfDocument {
            pdfView.document = pdfDocument
            context.coordinator.resetHover()
            // Re-run an open search against the new document *after* it is
            // installed, so highlights attach to the PDF the user sees.
            searchState?.syncDocument(pdfDocument)
            searchState?.reapplyHighlights()
        }
        // Keeps the search state pointing at the live PDFView so highlights and
        // navigation land in the view the user actually sees.
        searchState?.attach(pdfView)
    }

    static func dismantleNSView(_ pdfView: PDFView, coordinator: Coordinator) {
        coordinator.resetHover()
        coordinator.searchState?.detach(from: pdfView)
        // Release PDFKit's decoded page tile caches immediately on tab switch/close.
        pdfView.highlightedSelections = nil
        pdfView.setCurrentSelection(nil, animate: false)
        pdfView.document = nil
    }

    /// Debounces mouse movement into sentence-level hover contexts.
    final class Coordinator {
        weak var pdfView: HoverPDFView?
        weak var searchState: PDFSearchState?
        var onHover: ((HoverContext?) -> Void)?

        private var hoverTask: Task<Void, Never>?
        private var pendingPassage: String?

        deinit {
            hoverTask?.cancel()
        }

        func handleMouseMove(at point: NSPoint) {
            guard let pdfView,
                  let document = pdfView.document,
                  let page = pdfView.page(for: point, nearest: true) else {
                cancelPendingHover()
                return
            }
            let pagePoint = pdfView.convert(point, to: page)
            guard let context = Self.hoverContext(in: page, at: pagePoint, document: document) else {
                // Empty margin: cancel pending lookups, but keep any visible
                // explanation card so the user can move over to read it.
                cancelPendingHover()
                return
            }
            guard context.passage != pendingPassage else { return }
            hoverTask?.cancel()
            pendingPassage = context.passage
            hoverTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !Task.isCancelled, let self, self.pendingPassage == context.passage else { return }
                self.onHover?(context)
            }
        }

        func handleMouseExit() {
            cancelPendingHover()
        }

        func resetHover() {
            cancelPendingHover()
        }

        private func cancelPendingHover() {
            hoverTask?.cancel()
            hoverTask = nil
            pendingPassage = nil
        }

        static func hoverContext(in page: PDFPage, at point: NSPoint, document: PDFDocument) -> HoverContext? {
            guard let pageString = page.string, !pageString.isEmpty else { return nil }
            let text = pageString as NSString
            let index = page.characterIndex(at: point)
            guard index >= 0, index < text.length else { return nil }
            let bounds = page.characterBounds(at: index)
            guard !bounds.isEmpty, bounds.insetBy(dx: -3, dy: -3).contains(point) else { return nil }

            let sentence = sentenceRange(around: index, in: text)
            var passage = text.substring(with: sentence).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !passage.isEmpty else { return nil }
            if passage.count > 400 {
                passage = String(passage.prefix(400))
            }

            let contextRange = paragraphRange(around: sentence, in: text)
            let surrounding = text.substring(with: contextRange).trimmingCharacters(in: .whitespacesAndNewlines)

            return HoverContext(
                passage: passage,
                surrounding: surrounding,
                pageNumber: document.index(for: page) + 1,
                documentName: document.documentURL?.lastPathComponent
            )
        }

        private static func sentenceRange(around index: Int, in text: NSString) -> NSRange {
            // ., !, ?, newline, 。, ！, ？, ;, :
            let delimiters: Set<unichar> = [46, 33, 63, 10, 13, 12290, 65281, 65311, 59, 58]
            var start = index
            var scanned = 0
            while start > 0, scanned < 180 {
                let previous = text.character(at: start - 1)
                if delimiters.contains(previous) { break }
                start -= 1
                scanned += 1
            }
            var end = index
            scanned = 0
            while end < text.length, scanned < 180 {
                let current = text.character(at: end)
                end += 1
                scanned += 1
                if delimiters.contains(current) { break }
            }
            return NSRange(location: start, length: max(0, end - start))
        }

        private static func paragraphRange(around sentence: NSRange, in text: NSString) -> NSRange {
            let start = max(0, sentence.location - 400)
            let end = min(text.length, NSMaxRange(sentence) + 400)
            return NSRange(location: start, length: end - start)
        }
    }
}

/// PDFView subclass that reports mouse movement in view coordinates so the
/// coordinator can map it to a PDF page and sentence.
final class HoverPDFView: PDFView {
    var onMouseMoved: ((NSPoint) -> Void)?
    var onMouseExited: (() -> Void)?
    private var hoverTrackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let point = convert(event.locationInWindow, from: nil)
        onMouseMoved?(point)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onMouseExited?()
    }
}
