import Foundation

/// Centralized, platform-aware storage paths for myleaf.
/// Keeps filesystem layout conventions out of individual services and utilities.
enum AppPaths {
    static let appFolderName = "myleaf"

    /// Base directory for app-managed binaries and persistent support files.
    /// - macOS/iOS: `.../Application Support/myleaf`
    /// - Other platforms (future Linux/Windows ports): respects `$XDG_DATA_HOME` when set.
    nonisolated static var appSupportDirectory: URL {
        #if os(macOS) || os(iOS) || os(tvOS) || os(watchOS)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(appFolderName, isDirectory: true)
        #else
        if let xdg = ProcessInfo.processInfo.environment["XDG_DATA_HOME"], !xdg.isEmpty {
            return URL(fileURLWithPath: xdg, isDirectory: true).appendingPathComponent(appFolderName, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/share", isDirectory: true)
            .appendingPathComponent(appFolderName, isDirectory: true)
        #endif
    }

    /// Directory holding app-managed CLI binaries (`tectonic`, `pandoc`).
    nonisolated static var managedBinDirectory: URL {
        appSupportDirectory.appendingPathComponent("bin", isDirectory: true)
    }

    /// Base cache directory for regenerable files.
    nonisolated static var cachesDirectory: URL {
        #if os(macOS) || os(iOS) || os(tvOS) || os(watchOS)
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(appFolderName, isDirectory: true)
        #else
        if let xdg = ProcessInfo.processInfo.environment["XDG_CACHE_HOME"], !xdg.isEmpty {
            return URL(fileURLWithPath: xdg, isDirectory: true).appendingPathComponent(appFolderName, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent(appFolderName, isDirectory: true)
        #endif
    }

    /// File-backed preview PDF cache directory.
    nonisolated static var pdfCacheDirectory: URL {
        cachesDirectory.appendingPathComponent("pdfs", isDirectory: true)
    }

    /// Directory holding build, launch, and memory logs.
    nonisolated static var logsDirectory: URL {
        #if os(macOS)
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return library
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent(appFolderName, isDirectory: true)
        #elseif os(iOS) || os(tvOS) || os(watchOS)
        return cachesDirectory.appendingPathComponent("Logs", isDirectory: true)
        #else
        if let xdg = ProcessInfo.processInfo.environment["XDG_STATE_HOME"], !xdg.isEmpty {
            return URL(fileURLWithPath: xdg, isDirectory: true)
                .appendingPathComponent(appFolderName, isDirectory: true)
                .appendingPathComponent("logs", isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/state", isDirectory: true)
            .appendingPathComponent(appFolderName, isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
        #endif
    }
}
