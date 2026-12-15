import SwiftUI

/// Compact in-window tab strip for switching between open documents.
struct DocumentTabBar: View {
    var workspace: WorkspaceModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(workspace.tabs) { tab in
                DocumentTabItem(
                    tab: tab,
                    isActive: workspace.activeTabID == tab.id,
                    canClose: workspace.tabs.count > 1,
                    onSelect: { workspace.select(tab) },
                    onClose: { workspace.close(tab) }
                )
            }

            Divider()
                .frame(height: 16)

            Button(action: { workspace.newTab() }) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 28, height: 27)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New Tab (\u{2318}T)")

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 28)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct DocumentTabItem: View {
    var tab: EditorViewModel
    let isActive: Bool
    let canClose: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 5) {
            Image(systemName: tab.isPDFReaderMode ? "doc.richtext" : "doc.text")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            Text(tab.windowTitle)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 150, alignment: .leading)

            if canClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(isHovering || isActive ? 1 : 0)
                .help("Close Tab")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(isActive ? Color(nsColor: .controlBackgroundColor) : Color.clear)
        .overlay(alignment: .bottom) {
            if isActive {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(height: 2)
            }
        }
        .overlay(alignment: .trailing) {
            Divider()
                .frame(height: 14)
                .opacity(isActive ? 0 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { isHovering = $0 }
        .help(tab.windowTitle)
    }
}
