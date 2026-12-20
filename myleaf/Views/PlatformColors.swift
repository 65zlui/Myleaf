import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// Semantic, cross-platform colors for SwiftUI views so view code stays free of
/// `Color(nsColor: ...)` / `AppKit` imports.
extension Color {
    static var myleafWindowBackground: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #elseif canImport(UIKit)
        Color(uiColor: .systemBackground)
        #else
        Color.clear
        #endif
    }

    static var myleafControlBackground: Color {
        #if os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #elseif canImport(UIKit)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color.gray.opacity(0.1)
        #endif
    }

    static var myleafTextBackground: Color {
        #if os(macOS)
        Color(nsColor: .textBackgroundColor)
        #elseif canImport(UIKit)
        Color(uiColor: .systemBackground)
        #else
        Color.clear
        #endif
    }

    static var myleafSeparator: Color {
        #if os(macOS)
        Color(nsColor: .separatorColor)
        #elseif canImport(UIKit)
        Color(uiColor: .separator)
        #else
        Color.secondary.opacity(0.3)
        #endif
    }
}
