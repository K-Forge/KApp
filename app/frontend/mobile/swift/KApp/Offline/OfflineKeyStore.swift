import CryptoKit
import Foundation
import Security

/// The key that seals the offline copies, apart from the session's.
protocol OfflineKeyStore {
    /// Nil when there is no key yet. Throws when the key cannot be read just now (a locked phone): the copies
    /// are then left alone, not taken for damaged.
    func read() throws -> SymmetricKey?
    func save(_ key: SymmetricKey) throws
    func delete()
}

struct KeychainFailure: Error {
    let status: OSStatus
}

/// The Keychain: readable only while the phone is unlocked, and never restored onto another device.
struct KeychainOfflineKeyStore: OfflineKeyStore {
    var service = "co.edu.konradlorenz.kapp.offline"

    func read() throws -> SymmetricKey? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw KeychainFailure(status: status) }
        return SymmetricKey(data: data)
    }

    func save(_ key: SymmetricKey) throws {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainFailure(status: status) }
    }

    func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "current",
        ]
    }
}
