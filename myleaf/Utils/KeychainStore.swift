import Foundation
#if canImport(Security)
import Security
#endif

/// Platform-agnostic interface for storing small secrets such as API keys.
protocol SecretStoring {
    func string(for account: String) -> String?
    @discardableResult
    func set(_ value: String?, for account: String) -> Bool
}

#if canImport(Security)
/// Minimal Keychain wrapper conforming to `SecretStoring`.
final class KeychainSecretStore: SecretStoring {
    private let service: String

    init(service: String = "com.65zlui.myleaf") {
        self.service = service
    }

    func string(for account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    func set(_ value: String?, for account: String) -> Bool {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return true }
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }
}

/// Static convenience facade preserving existing call sites.
enum KeychainStore {
    static let shared: any SecretStoring = KeychainSecretStore()

    static func string(for account: String) -> String? {
        shared.string(for: account)
    }

    @discardableResult
    static func set(_ value: String?, for account: String) -> Bool {
        shared.set(value, for: account)
    }
}
#endif
