import Foundation

/// Manages recent project history using UserDefaults.
/// File path: ~/Library/Preferences/com.myleaf.app.plist (via UserDefaults.standard)
@Observable
@MainActor
final class ProjectHistoryManager {
    static let shared = ProjectHistoryManager()

    private let maxHistoryCount = 10
    private let historyKey = "recentProjectPaths"
    private let autoSaveKey = "autoSaveEnabled"
    private let store: any KeyValueStoring

    /// Recent project file paths, most recent first
    var recentProjects: [URL] {
        let paths = store.stringArray(forKey: historyKey) ?? []
        return paths.compactMap { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Whether the user has any valid project history
    var hasHistory: Bool {
        !recentProjects.isEmpty
    }

    /// The most recently opened project
    var lastProject: URL? {
        recentProjects.first
    }

    /// Auto-save toggle, default ON
    var isAutoSaveEnabled: Bool {
        get {
            if store.object(forKey: autoSaveKey) == nil {
                return true // default ON
            }
            return store.bool(forKey: autoSaveKey)
        }
        set {
            store.set(newValue, forKey: autoSaveKey)
        }
    }

    init(store: any KeyValueStoring = UserDefaultsKeyValueStore()) {
        self.store = store
    }

    /// Record a project as recently opened
    func recordProject(_ url: URL) {
        var paths = store.stringArray(forKey: historyKey) ?? []
        let path = url.path

        // Remove if already exists (will re-add at top)
        paths.removeAll { $0 == path }

        // Insert at front
        paths.insert(path, at: 0)

        // Limit count
        if paths.count > maxHistoryCount {
            paths = Array(paths.prefix(maxHistoryCount))
        }

        store.set(paths, forKey: historyKey)
    }

    /// Remove a project from history
    func removeProject(_ url: URL) {
        var paths = store.stringArray(forKey: historyKey) ?? []
        paths.removeAll { $0 == url.path }
        store.set(paths, forKey: historyKey)
    }

    /// Clear all history
    func clearHistory() {
        store.removeObject(forKey: historyKey)
    }
}
