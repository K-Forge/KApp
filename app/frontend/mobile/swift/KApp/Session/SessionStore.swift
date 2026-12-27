import Foundation
import Security

/// Where a session outlives the app.
protocol SessionStore {
    func load() -> Session?
    func save(_ session: Session)
    func clear()
}

/// The Keychain: encrypted at rest, readable after the first unlock, and never in a backup that
/// restores onto another device. A student stays signed in on their own phone.
struct KeychainSessionStore: SessionStore {
    private let service = "co.edu.konradlorenz.kapp.session"
    private let account = "current"

    func load() -> Session? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }

    func save(_ session: Session) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        clear()
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    func clear() {
        delete()
    }

    /// `clear()`, saying whether the Keychain holds no session now.
    @discardableResult
    func delete() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

/// Keeps nothing past the process. For tests and previews.
final class MemorySessionStore: SessionStore {
    private(set) var session: Session?

    init(session: Session? = nil) {
        self.session = session
    }

    func load() -> Session? { session }
    func save(_ session: Session) { self.session = session }
    func clear() { session = nil }
}
