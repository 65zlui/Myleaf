import Foundation
import Observation

/// Snapshot of a tab's document state so it can be reopened after closing.
struct TabSnapshot {
    let sourceText: String
    let savedText: String
    let fileURL: URL?
    let showWelcome: Bool
    let pdfURL: URL?
    let returnsToWelcomeOnClosePDF: Bool

    init(
        sourceText: String,
        savedText: String,
        fileURL: URL?,
        showWelcome: Bool,
        pdfURL: URL?,
        returnsToWelcomeOnClosePDF: Bool = false
    ) {
        self.sourceText = sourceText
        self.savedText = savedText
        self.fileURL = fileURL
        self.showWelcome = showWelcome
        self.pdfURL = pdfURL
        self.returnsToWelcomeOnClosePDF = returnsToWelcomeOnClosePDF
    }
}

/// Owns the open document tabs in a window and tracks the active one.
@Observable
@MainActor
final class WorkspaceModel {
    private(set) var tabs: [EditorViewModel]
    var activeTabID: UUID
    private(set) var closedTabs: [TabSnapshot] = []
    private let maxClosedTabs = 10

    var activeTab: EditorViewModel {
        if let active = tabs.first(where: { $0.id == activeTabID }) {
            return active
        }
        return tabs[0]
    }

    init() {
        let first = EditorViewModel()
        tabs = [first]
        activeTabID = first.id
    }

    func newTab() {
        // Explicit new tabs start on the Welcome screen instead of reopening
        // the last project again.
        let tab = EditorViewModel(restoreLastProject: false)
        tabs.append(tab)
        activeTabID = tab.id
    }

    func select(_ tab: EditorViewModel) {
        guard tabs.contains(where: { $0.id == tab.id }) else { return }
        activeTabID = tab.id
    }

    func close(_ tab: EditorViewModel) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        closedTabs.append(tab.makeSnapshot())
        if closedTabs.count > maxClosedTabs {
            closedTabs.removeFirst(closedTabs.count - maxClosedTabs)
        }
        tab.shutdown()
        tabs.remove(at: index)

        if tabs.isEmpty {
            newTab()
            return
        }
        if activeTabID == tab.id {
            let nextIndex = min(index, tabs.count - 1)
            activeTabID = tabs[nextIndex].id
        }
    }

    func closeActiveTab() {
        close(activeTab)
    }

    func reopenClosedTab() {
        guard let snapshot = closedTabs.popLast() else { return }
        let tab = EditorViewModel(restoreLastProject: false)
        tab.restore(from: snapshot)
        tabs.append(tab)
        activeTabID = tab.id
    }

    func nextTab() {
        guard tabs.count > 1,
              let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        activeTabID = tabs[(index + 1) % tabs.count].id
    }

    func previousTab() {
        guard tabs.count > 1,
              let index = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        activeTabID = tabs[(index - 1 + tabs.count) % tabs.count].id
    }

    func selectTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        activeTabID = tabs[index].id
    }

    func selectLastTab() {
        guard let last = tabs.last else { return }
        activeTabID = last.id
    }
}
