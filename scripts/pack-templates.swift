#!/usr/bin/env swift
// Packs plaintext templates (`myleaf/Resources/Templates/templates.json` +
// referenced `.tex` files) into an encrypted `templates.mlpack` bundle.
//
// Usage:
//   swift scripts/pack-templates.swift

import Foundation
import CryptoKit

struct TemplateMetadata: Decodable {
    let id: String
    let name: String
    let subtitle: String
    let category: String
    let file: String
}

struct TemplateManifest: Decodable {
    let templates: [TemplateMetadata]
}

struct PackedTemplate: Encodable {
    let id: String
    let name: String
    let subtitle: String
    let category: String
    let content: String
}

let magic = Data([0x4D, 0x4C, 0x54, 0x50]) // "MLTP"
let formatVersion: UInt8 = 0x01
let keyBytes: [UInt8] = [
    0x3B, 0x91, 0xE4, 0x22, 0x7A, 0xC8, 0x05, 0x5D,
    0xA6, 0x19, 0xF0, 0x4E, 0x83, 0x62, 0xD7, 0x2B,
    0x48, 0xBC, 0x11, 0x95, 0x6E, 0x03, 0xF4, 0x7C,
    0xD2, 0x5A, 0x89, 0x36, 0xCE, 0x41, 0x9F, 0x08
]

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let templatesDir = rootURL.appendingPathComponent("myleaf/Resources/Templates", isDirectory: true)
let manifestURL = templatesDir.appendingPathComponent("templates.json")
let outputURL = templatesDir.appendingPathComponent("templates.mlpack")

let manifestData = try Data(contentsOf: manifestURL)
let manifest = try JSONDecoder().decode(TemplateManifest.self, from: manifestData)

var packed: [PackedTemplate] = []
for meta in manifest.templates {
    let texURL = templatesDir.appendingPathComponent(meta.file)
    let content = try String(contentsOf: texURL, encoding: .utf8)
    packed.append(PackedTemplate(
        id: meta.id,
        name: meta.name,
        subtitle: meta.subtitle,
        category: meta.category,
        content: content
    ))
}

let plaintext = try JSONEncoder().encode(packed)
let sealed = try AES.GCM.seal(plaintext, using: SymmetricKey(data: Data(keyBytes)))
guard let combined = sealed.combined else {
    fatalError("Failed to seal template payload")
}

var output = Data()
output.append(magic)
output.append(formatVersion)
output.append(combined)

try output.write(to: outputURL, options: .atomic)
print("Packed \(packed.count) templates -> \(outputURL.path) (\(output.count) bytes)")
