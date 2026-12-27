import Foundation
import Security

/// Tells the first launch after an install. The Keychain outlives the app and `UserDefaults` does not: without this,
/// reinstalling KApp signs the last person in again.
///
/// **An update from a build without the mark looks the same**, so it signs out once. From then on an update closes
/// nothing.
struct InstallMark {
    static let key = "KAppInstalled"

    let defaults: UserDefaults
    /// False before the phone's first unlock after a restart, when iOS may already have started the app:
    /// `UserDefaults` can read as empty then, which is not a new install.
    var protectedDataAvailable: () -> Bool = InstallMark.keychainAnswers

    /// Runs `wipe` if this is the first launch of the install. When it cannot tell yet it does and writes nothing:
    /// it is asked again later.
    func check(_ wipe: () -> Void) {
        guard protectedDataAvailable(), !defaults.bool(forKey: Self.key) else { return }
        wipe()
        defaults.set(true, forKey: Self.key)
    }

    /// The Keychain refuses items of this class until the first unlock. Asked this way and not through
    /// `UIApplication`, which may not exist yet when the app's model is made.
    static func keychainAnswers() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "co.edu.konradlorenz.kapp.install",
            kSecAttrAccount as String: "probe",
        ]
        var item = query
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        item[kSecValueData as String] = Data()
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecDuplicateItem else { return added == errSecSuccess }
        var read = query
        read[kSecReturnData as String] = true
        var found: CFTypeRef?
        return SecItemCopyMatching(read as CFDictionary, &found) == errSecSuccess
    }
}
