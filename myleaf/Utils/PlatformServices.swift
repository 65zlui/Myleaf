import Foundation
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// Platform-agnostic clipboard write abstraction.
@MainActor
protocol ClipboardServicing {
    func copy(_ text: String)
}

/// Platform-agnostic abstraction for revealing or opening local files/folders.
@MainActor
protocol FileOpeningServicing {
    func reveal(url: URL)
    func open(url: URL)
}

#if os(macOS)
@MainActor
final class MacOSClipboardService: ClipboardServicing {
    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

@MainActor
final class MacOSFileOpeningService: FileOpeningServicing {
    func reveal(url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func open(url: URL) {
        NSWorkspace.shared.open(url)
    }
}
#elseif canImport(UIKit)
@MainActor
final class UIKitClipboardService: ClipboardServicing {
    func copy(_ text: String) {
        UIPasteboard.general.string = text
    }
}

@MainActor
final class NoOpFileOpeningService: FileOpeningServicing {
    func reveal(url: URL) {}
    func open(url: URL) {}
}
#else
@MainActor
final class NoOpClipboardService: ClipboardServicing {
    func copy(_ text: String) {}
}

@MainActor
final class NoOpFileOpeningService: FileOpeningServicing {
    func reveal(url: URL) {}
    func open(url: URL) {}
}
#endif

/// Default platform service instances for SwiftUI views and models.
@MainActor
enum PlatformServices {
    #if os(macOS)
    static let clipboard: any ClipboardServicing = MacOSClipboardService()
    static let fileOpener: any FileOpeningServicing = MacOSFileOpeningService()
    static func defaultFileDialog() -> any FileDialogServicing {
        MacOSFileDialogService()
    }
    #elseif canImport(UIKit)
    static let clipboard: any ClipboardServicing = UIKitClipboardService()
    static let fileOpener: any FileOpeningServicing = NoOpFileOpeningService()
    static func defaultFileDialog() -> any FileDialogServicing {
        preconditionFailure("Provide a FileDialogServicing implementation on this platform.")
    }
    #else
    static let clipboard: any ClipboardServicing = NoOpClipboardService()
    static let fileOpener: any FileOpeningServicing = NoOpFileOpeningService()
    static func defaultFileDialog() -> any FileDialogServicing {
        preconditionFailure("Provide a FileDialogServicing implementation on this platform.")
    }
    #endif
}
