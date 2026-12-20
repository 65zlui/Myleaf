import Foundation

/// Stores the latest compiled PDFs on disk so PDFKit can open them file-backed
/// instead of keeping a full `Data` copy in memory. Keeps only a few files.
enum PDFCache {

    static let maxFiles = 3

    private static let pinnedLock = NSLock()
    nonisolated(unsafe) private static var pinnedPathCounts: [String: Int] = [:]

    /// Marks a cached PDF URL as actively displayed so `prune` will not remove it.
    static func pin(_ url: URL?) {
        guard let path = url?.standardizedFileURL.path else { return }
        pinnedLock.lock()
        pinnedPathCounts[path, default: 0] += 1
        pinnedLock.unlock()
    }

    /// Releases a previously pinned cached PDF URL.
    static func unpin(_ url: URL?) {
        guard let path = url?.standardizedFileURL.path else { return }
        pinnedLock.lock()
        if let count = pinnedPathCounts[path] {
            if count <= 1 {
                pinnedPathCounts.removeValue(forKey: path)
            } else {
                pinnedPathCounts[path] = count - 1
            }
        }
        pinnedLock.unlock()
    }

    private static func snapshotPinnedPaths() -> Set<String> {
        pinnedLock.lock()
        defer { pinnedLock.unlock() }
        return Set(pinnedPathCounts.keys)
    }

    static var directory: URL {
        AppPaths.pdfCacheDirectory
    }

    /// Copies a freshly compiled PDF into the cache and returns its URL.
    static func store(_ source: URL) -> URL? {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent("preview-\(UUID().uuidString).pdf")

            do {
                try fm.moveItem(at: source, to: destination)
            } catch {
                try fm.copyItem(at: source, to: destination)
            }

            prune()
            return destination
        } catch {
            return nil
        }
    }

    static func remove(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Keeps the most recently modified `keeping` PDFs, never deleting URLs
    /// currently referenced by open tabs.
    static func prune(keeping: Int = maxFiles, excluding protectedURLs: Set<URL> = []) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        var protectedPaths = snapshotPinnedPaths()
        protectedPaths.formUnion(protectedURLs.map { $0.standardizedFileURL.path })
        let pdfs = files
            .filter { $0.pathExtension == "pdf" }
            .filter { !protectedPaths.contains($0.standardizedFileURL.path) }
            .sorted { lhs, rhs in
                let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return left < right
            }

        for url in pdfs.dropLast(keeping) {
            try? fm.removeItem(at: url)
        }
    }

    static func byteCount(of url: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
    }
}
