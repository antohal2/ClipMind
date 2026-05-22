import Foundation
import Security

enum KeychainError: LocalizedError {
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return "Keychain operation failed with status \(status)."
        }
    }
}

/// Stores and retrieves per-provider API keys using the Security framework.
///
/// Keys are stored as kSecClassGenericPassword items:
///   service  = KeychainStore.service
///   account  = providerID.uuidString
struct KeychainStore {
    let service: String

    init(service: String = "com.clipmind.app.providerKeys") {
        self.service = service
    }

    /// Saves `key` for `providerID`. Passing an empty string deletes the item.
    func setKey(_ key: String, for providerID: UUID) throws {
        if key.isEmpty {
            try deleteKey(for: providerID)
            return
        }

        let data = Data(key.utf8)
        let account = providerID.uuidString

        if self.key(for: providerID) != nil {
            let query = baseQuery(account: account)
            let attributes: [CFString: Any] = [kSecValueData: data]
            let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            guard status == errSecSuccess else {
                throw KeychainError.unexpectedStatus(status)
            }
        } else {
            var item = baseQuery(account: account)
            item[kSecValueData] = data
            let status = SecItemAdd(item as CFDictionary, nil)
            guard status == errSecSuccess else {
                throw KeychainError.unexpectedStatus(status)
            }
        }
    }

    /// Returns the stored key for `providerID`, or `nil` if none exists.
    func key(for providerID: UUID) -> String? {
        var query = baseQuery(account: providerID.uuidString)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8)
        else { return nil }

        return string
    }

    /// Removes the stored key for `providerID`. Silently succeeds if the item doesn't exist.
    func deleteKey(for providerID: UUID) throws {
        let query = baseQuery(account: providerID.uuidString)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Private

    private func baseQuery(account: String) -> [CFString: Any] {
        [
            kSecClass:   kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
    }
}
