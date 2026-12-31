import CryptoKit
import Foundation

/// A copy read back from `OfflineCache`, with when it was saved.
struct Cached<Value> {
    let value: Value
    let savedAt: Date
}

/// What is sealed: whose it is, from when, and the answer itself.
private struct Envelope<Value> {
    let owner: String
    let savedAt: Date
    let value: Value
}

extension Envelope: Encodable where Value: Encodable {}
extension Envelope: Decodable where Value: Decodable {}

/// The last good answer of the reads a screen is drawn from, one sealed file each, to be shown when there is no
/// network. The same rules as Android's `OfflineCache`.
///
/// The copies hold a profile, a timetable and grades, so each is sealed with AES-GCM under a key of its own and never
/// reaches the disk in the clear. A copy belongs to one account: nobody else opens it, and it goes, with the key,
/// when the session ends or another account comes in.
///
/// Never throws: a copy that cannot be written is simply not there next time, and a damaged one is deleted and is as
/// good as none.
final class OfflineCache: @unchecked Sendable {
    /// What one session writes and reads with. After `clear()`, or once another account has its own, it does
    /// nothing: a read that ends after the sign-out cannot bring the copy back.
    struct Account {
        fileprivate let cache: OfflineCache
        fileprivate let owner: String
        fileprivate let generation: Int

        func save<Value: Encodable>(_ value: Value, as name: String) { cache.save(value, as: name, for: self) }

        func read<Value: Decodable>(_ type: Value.Type, from name: String) -> Cached<Value>? {
            cache.read(type, from: name, for: self)
        }

        /// The server no longer gives this answer: the copy of it goes.
        func remove(_ name: String) { cache.remove(name, for: self) }

        /// Takes away the copies whose name starts with `prefix` and sorts before `name`: with dated names, the old ones.
        func remove(prefixed prefix: String, before name: String) { cache.remove(prefixed: prefix, before: name, for: self) }
    }

    private let folder: URL
    private let keys: OfflineKeyStore
    private let now: () -> Date
    /// Every operation goes through it, so a `clear()` never falls in the middle of a write.
    private let lock = NSLock()
    private var generation = 0
    private var owner: String?

    /// The Keychain outlives the app: `InstallMark` has `clear()` called on the first launch after an install.
    init(folder: URL, keys: OfflineKeyStore, now: @escaping () -> Date = Date.init) {
        self.folder = folder
        self.keys = keys
        self.now = now
    }

    static func standard() -> OfflineCache {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return OfflineCache(
            folder: base.appendingPathComponent("offline", isDirectory: true),
            keys: KeychainOfflineKeyStore()
        )
    }

    /// The handle for `userId`'s session. Another account that had one in this launch loses its copies here; across
    /// launches nothing is remembered, so the app calls `clear()` when it opens without a session and before a new one.
    func account(_ userId: String) -> Account {
        lock.withLock {
            if let owner, owner != userId {
                generation += 1
                delete()
            }
            owner = userId
            return Account(cache: self, owner: userId, generation: generation)
        }
    }

    /// The session ended: the copies and their key go.
    func clear() {
        lock.withLock {
            generation += 1
            owner = nil
            delete()
        }
    }

    private func save<Value: Encodable>(_ value: Value, as name: String, for account: Account) {
        lock.withLock {
            guard account.generation == generation else { return }
            // A key that cannot be read just now (a locked phone) leaves the last copy: it still says from when.
            let key: SymmetricKey
            do { key = try keys.read() ?? newKey() } catch { return }
            do {
                let plain = try JSONEncoder().encode(
                    Envelope(owner: account.owner, savedAt: now(), value: value)
                )
                guard let sealed = try AES.GCM.seal(plain, using: key, authenticating: Data(name.utf8)).combined else { return }
                try makeFolder()
                try sealed.write(to: file(name), options: [.atomic, .completeFileProtection])
            } catch {
                // An older copy would pass for the last answer.
                try? FileManager.default.removeItem(at: file(name))
            }
        }
    }

    private func read<Value: Decodable>(_ type: Value.Type, from name: String, for account: Account) -> Cached<Value>? {
        lock.withLock {
            guard account.generation == generation else { return nil }
            let url = file(name)
            guard let data = try? Data(contentsOf: url) else { return nil }
            let key: SymmetricKey?
            do { key = try keys.read() } catch { return nil }
            guard let key,
                  let plain = try? AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key, authenticating: Data(name.utf8)),
                  let saved = try? JSONDecoder().decode(Envelope<Value>.self, from: plain),
                  saved.owner == account.owner
            else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            return Cached(value: saved.value, savedAt: saved.savedAt)
        }
    }

    private func remove(_ name: String, for account: Account) {
        lock.withLock {
            guard account.generation == generation else { return }
            try? FileManager.default.removeItem(at: file(name))
        }
    }

    private func remove(prefixed prefix: String, before name: String, for account: Account) {
        lock.withLock {
            guard account.generation == generation else { return }
            let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            for entry in files where entry.hasPrefix(prefix) && (entry as NSString).deletingPathExtension < name {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(entry))
            }
        }
    }

    private func newKey() throws -> SymmetricKey {
        let key = SymmetricKey(size: .bits256)
        try keys.save(key)
        return key
    }

    private func makeFolder() throws {
        var directory = folder
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
    }

    private func delete() {
        try? FileManager.default.removeItem(at: folder)
        keys.delete()
    }

    private func file(_ name: String) -> URL { folder.appendingPathComponent("\(name).sealed") }
}
