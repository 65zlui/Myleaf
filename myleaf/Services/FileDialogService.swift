import Foundation
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

/// Platform-agnostic abstraction for open/save file dialogs.
/// Keeping panels behind this protocol lets ViewModels and Services stay
/// testable and decoupled from AppKit (`NSOpenPanel` / `NSSavePanel`).
@MainActor
protocol FileDialogServicing {
    func chooseOpenFile(allowedExtensions: [String]) -> URL?
    func chooseSaveDestination(allowedExtensions: [String], suggestedName: String) -> URL?
}

#if os(macOS)
@MainActor
final class MacOSFileDialogService: FileDialogServicing {
    func chooseOpenFile(allowedExtensions: [String]) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.contentTypes(for: allowedExtensions)
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    func chooseSaveDestination(allowedExtensions: [String], suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = Self.contentTypes(for: allowedExtensions)
        panel.nameFieldStringValue = suggestedName
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    private static func contentTypes(for extensions: [String]) -> [UTType] {
        extensions.compactMap { ext in
            switch ext.lowercased() {
            case "pdf":
                return .pdf
            default:
                return UTType(filenameExtension: ext)
            }
        }
    }
}
#endif
