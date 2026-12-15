import Testing
import Foundation
@testable import myleaf

@MainActor
struct WorkspaceModelTests {

    @Test func startsWithOneActiveTab() {
        let workspace = WorkspaceModel()
        #expect(workspace.tabs.count == 1)
        #expect(workspace.activeTab.id == workspace.tabs[0].id)
    }

    @Test func newTabBecomesActive() {
        let workspace = WorkspaceModel()
        let first = workspace.activeTab
        workspace.newTab()
        #expect(workspace.tabs.count == 2)
        #expect(workspace.activeTab.id != first.id)
        #expect(workspace.activeTabID == workspace.tabs[1].id)
    }

    @Test func selectingAndClosingTabSwitchesToNeighbor() {
        let workspace = WorkspaceModel()
        let first = workspace.activeTab
        workspace.newTab()
        let second = workspace.activeTab

        workspace.select(first)
        #expect(workspace.activeTabID == first.id)

        workspace.close(first)
        #expect(workspace.tabs.count == 1)
        #expect(workspace.activeTabID == second.id)
    }

    @Test func closingLastTabCreatesReplacement() {
        let workspace = WorkspaceModel()
        let first = workspace.activeTab
        workspace.close(first)
        #expect(workspace.tabs.count == 1)
        #expect(workspace.activeTab.id != first.id)
    }

    @Test func nextAndPreviousTabWrapAround() {
        let workspace = WorkspaceModel()
        let first = workspace.activeTab
        workspace.newTab()
        let second = workspace.activeTab
        workspace.newTab()
        let third = workspace.activeTab

        workspace.nextTab()
        #expect(workspace.activeTabID == first.id)
        workspace.previousTab()
        #expect(workspace.activeTabID == third.id)
        workspace.previousTab()
        #expect(workspace.activeTabID == second.id)
    }

    @Test func selectTabByIndexAndLast() {
        let workspace = WorkspaceModel()
        let first = workspace.activeTab
        workspace.newTab()
        workspace.newTab()
        let third = workspace.activeTab

        workspace.selectTab(at: 0)
        #expect(workspace.activeTabID == first.id)
        workspace.selectLastTab()
        #expect(workspace.activeTabID == third.id)

        workspace.selectTab(at: 99)
        #expect(workspace.activeTabID == third.id)
    }

    @Test func reopenClosedTabRestoresDocumentText() {
        let workspace = WorkspaceModel()
        let first = workspace.activeTab
        first.document.sourceText = "unsaved draft content"
        workspace.close(first)
        #expect(workspace.closedTabs.count == 1)

        workspace.reopenClosedTab()
        #expect(workspace.closedTabs.isEmpty)
        #expect(workspace.tabs.count == 2)
        #expect(workspace.activeTab.document.sourceText == "unsaved draft content")
    }
}
