import Foundation

// MARK: - Template Metadata (decoded from templates.json)

private struct TemplateMetadata: Decodable {
    let id: String
    let name: String
    let subtitle: String
    let category: String
    let file: String
}

private struct PackedTemplateRecord: Decodable {
    let id: String
    let name: String
    let subtitle: String
    let category: String
    let content: String
}

// MARK: - TemplateManager

final class TemplateManager {

    static let shared = TemplateManager()

    /// Whether templates are loaded from the source directory (dev) or app bundle (production).
    private let isDevelopmentMode: Bool

    /// The base URL for loading templates (source dir or bundle resources).
    private let templatesBaseURL: URL

    var templatesDir: URL { templatesBaseURL }

    /// All templates loaded from the encrypted pack (or plaintext manifest in local dev fallback).
    private(set) var allTemplates: [Template] = []

    internal init() {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Services/
            .deletingLastPathComponent()   // myleaf/
            .appendingPathComponent("Resources/Templates", isDirectory: true)

        let fm = FileManager.default
        let sourcePack = sourceURL.appendingPathComponent(TemplatePackCrypto.fileName)
        let sourceManifest = sourceURL.appendingPathComponent("templates.json")

        if fm.fileExists(atPath: sourcePack.path) || fm.fileExists(atPath: sourceManifest.path) {
            isDevelopmentMode = true
            templatesBaseURL = sourceURL
        } else {
            isDevelopmentMode = false
            templatesBaseURL = Bundle.main.resourceURL ?? sourceURL
        }
        allTemplates = loadTemplates()
    }

    func templates(for category: TemplateCategory) -> [Template] {
        allTemplates.filter { $0.category == category }
    }

    // MARK: - Loading

    private func loadTemplates() -> [Template] {
        let packURL = templatesBaseURL.appendingPathComponent(TemplatePackCrypto.fileName)
        if let packed = loadFromEncryptedPack(at: packURL), !packed.isEmpty {
            return packed
        }
        return loadFromPlaintextManifest()
    }

    private func loadFromEncryptedPack(at url: URL) -> [Template]? {
        guard let data = try? Data(contentsOf: url),
              let plaintext = try? TemplatePackCrypto.decrypt(data),
              let records = try? JSONDecoder().decode([PackedTemplateRecord].self, from: plaintext) else {
            return nil
        }

        return records.compactMap { record in
            guard let category = TemplateCategory(rawValue: record.category) else {
                return nil
            }
            return Template(
                id: record.id,
                name: record.name,
                subtitle: record.subtitle,
                category: category,
                content: record.content
            )
        }
    }

    private func loadFromPlaintextManifest() -> [Template] {
        let jsonURL = templatesBaseURL.appendingPathComponent("templates.json")

        guard let jsonData = try? Data(contentsOf: jsonURL),
              let manifest = try? JSONDecoder().decode(TemplateManifest.self, from: jsonData) else {
            return []
        }

        var templates: [Template] = []
        for meta in manifest.templates {
            let fileURL: URL
            if isDevelopmentMode {
                fileURL = templatesBaseURL.appendingPathComponent(meta.file)
            } else {
                let fileName = (meta.file as NSString).lastPathComponent
                fileURL = templatesBaseURL.appendingPathComponent(fileName)
            }

            guard let category = TemplateCategory(rawValue: meta.category),
                  let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
                continue
            }
            templates.append(Template(
                id: meta.id,
                name: meta.name,
                subtitle: meta.subtitle,
                category: category,
                content: content
            ))
        }
        return templates
    }
}

// MARK: - Manifest (top-level JSON object)

private struct TemplateManifest: Decodable {
    let templates: [TemplateMetadata]
}
