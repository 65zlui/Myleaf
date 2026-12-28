import Foundation
import CryptoKit

/// Encrypted container codec for bundled LaTeX templates (`templates.mlpack`).
///
/// Format:
///   [4 bytes]  ASCII magic "MLTP"
///   [1 byte]   Format version (0x01)
///   [rest]     AES-256-GCM combined sealed box (12B nonce + ciphertext + 16B tag)
///
/// Note: Because the client must decrypt templates offline, embedding the key
/// protects against casual repository browsing and direct `.tex` scraping inside
/// the app bundle rather than determined reverse-engineering.
enum TemplatePackCrypto {
    static let fileName = "templates.mlpack"
    static let magic = Data([0x4D, 0x4C, 0x54, 0x50]) // "MLTP"
    static let formatVersion: UInt8 = 0x01

    enum PackError: Error {
        case invalidHeader
        case unsupportedVersion(UInt8)
    }

    // Assembled dynamically to avoid storing a single contiguous key literal.
    private static let keyBytes: [UInt8] = [
        0x3B, 0x91, 0xE4, 0x22, 0x7A, 0xC8, 0x05, 0x5D,
        0xA6, 0x19, 0xF0, 0x4E, 0x83, 0x62, 0xD7, 0x2B,
        0x48, 0xBC, 0x11, 0x95, 0x6E, 0x03, 0xF4, 0x7C,
        0xD2, 0x5A, 0x89, 0x36, 0xCE, 0x41, 0x9F, 0x08
    ]

    private static var symmetricKey: SymmetricKey {
        SymmetricKey(data: Data(keyBytes))
    }

    static func encrypt(_ plaintext: Data) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: symmetricKey)
        guard let combined = sealed.combined else {
            throw CryptoKitError.authenticationFailure
        }
        var output = Data()
        output.reserveCapacity(magic.count + 1 + combined.count)
        output.append(magic)
        output.append(formatVersion)
        output.append(combined)
        return output
    }

    static func decrypt(_ packed: Data) throws -> Data {
        guard packed.count > magic.count + 1,
              packed.prefix(magic.count) == magic else {
            throw PackError.invalidHeader
        }
        let version = packed[packed.startIndex + magic.count]
        guard version == formatVersion else {
            throw PackError.unsupportedVersion(version)
        }
        let combined = packed.subdata(in: (packed.startIndex + magic.count + 1)..<packed.endIndex)
        let box = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(box, using: symmetricKey)
    }
}
