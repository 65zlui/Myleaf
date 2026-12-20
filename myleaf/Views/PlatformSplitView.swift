import SwiftUI

/// Horizontal split container wrapping `HSplitView` on macOS and falling back
/// to a side-by-side layout with a divider on platforms without `HSplitView`.
struct PlatformSplitView<Leading: View, Trailing: View>: View {
    private let leading: Leading
    private let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        #if os(macOS)
        HSplitView {
            leading
            trailing
        }
        #else
        HStack(spacing: 0) {
            leading
            Divider()
            trailing
        }
        #endif
    }
}
