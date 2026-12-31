import CryptoKit
import XCTest
@testable import KApp

/// The key kept in memory, which can be made to answer as a locked phone does.
final class MemoryOfflineKeys: OfflineKeyStore {
    var key: SymmetricKey?
    var locked = false

    func read() throws -> SymmetricKey? {
        if locked { throw KeychainFailure(status: errSecInteractionNotAllowed) }
        return key
    }
    func save(_ key: SymmetricKey) throws { self.key = key }
    func delete() { key = nil }
}

final class OfflineCacheTests: XCTestCase {
    private var folder: URL!
    private var keys: MemoryOfflineKeys!
    private let suite = "offline-\(UUID().uuidString)"
    private let saved = Date(timeIntervalSince1970: 1_790_000_000)

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("offline-\(UUID().uuidString)", isDirectory: true)
        keys = MemoryOfflineKeys()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func cache() -> OfflineCache {
        let date = saved
        return OfflineCache(folder: folder, keys: keys, now: { date })
    }

    private var file: URL { folder.appendingPathComponent("week.sealed") }

    func testACopyComesBackWithWhenItWasSavedAndNeverInTheClear() throws {
        cache().account("user-a").save(["Cálculo"], as: "week")

        let copy = cache().account("user-a").read([String].self, from: "week")
        XCTAssertEqual(copy?.value, ["Cálculo"])
        XCTAssertEqual(copy?.savedAt, saved)
        let data = try Data(contentsOf: file)
        XCTAssertNil(data.range(of: Data("Cálculo".utf8)))
        XCTAssertNil(data.range(of: Data("user-a".utf8)))
    }

    func testTheFilesStayOutOfTheBackups() throws {
        cache().account("user-a").save(1, as: "week")
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testACopyIsNotOpenedForAnotherAccountNotEvenByALaterLaunch() {
        cache().account("user-a").save(1, as: "week")
        XCTAssertNil(cache().account("user-b").read(Int.self, from: "week"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testAnotherAccountTakingOverDeletesTheCopiesAndTheirKey() {
        let cache = cache()
        let first = cache.account("user-a")
        first.save(1, as: "week")
        _ = cache.account("user-b")

        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertNil(keys.key)
        first.save(1, as: "week")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "the account that left writes nothing")
    }

    func testAReadThatEndsAfterTheSignOutCannotWriteTheCopyBack() {
        let cache = cache()
        let session = cache.account("user-a")
        session.save(1, as: "week")

        cache.clear()
        session.save(2, as: "week")

        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertNil(keys.key)
        XCTAssertNil(session.read(Int.self, from: "week"))
    }

    func testWritesRacingTheSignOutLeaveNothing() {
        let cache = cache()
        let session = cache.account("user-a")
        DispatchQueue.concurrentPerform(iterations: 200) { turn in
            if turn == 100 { cache.clear() } else { session.save(turn, as: "week") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertNil(keys.key)
    }

    func testADamagedCopyIsDeletedAndIsAsGoodAsNone() throws {
        let session = cache().account("user-a")
        session.save(1, as: "week")
        try Data("rota".utf8).write(to: file)

        XCTAssertNil(session.read(Int.self, from: "week"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testACopyOfOneNameIsNotReadAsAnother() throws {
        let session = cache().account("user-a")
        session.save(1, as: "week")
        try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent("profile.sealed"))

        XCTAssertNil(session.read(Int.self, from: "profile"))
    }

    func testALockedPhoneKeepsTheCopy() {
        let session = cache().account("user-a")
        session.save(1, as: "week")
        keys.locked = true

        XCTAssertNil(session.read(Int.self, from: "week"))
        keys.locked = false
        XCTAssertEqual(session.read(Int.self, from: "week")?.value, 1)
    }

    func testASaveWithThePhoneLockedKeepsTheCopyBefore() {
        let session = cache().account("user-a")
        session.save(1, as: "week")

        keys.locked = true
        session.save(2, as: "week")
        keys.locked = false

        XCTAssertEqual(session.read(Int.self, from: "week")?.value, 1)
    }

    func testARemovedCopyIsGone() {
        let session = cache().account("user-a")
        session.save(1, as: "week")
        session.remove("week")
        XCTAssertNil(session.read(Int.self, from: "week"))
    }

    func testTheKeychainKeepsTheKeyAndForgetsIt() throws {
        let store = KeychainOfflineKeyStore(service: suite)
        let key = SymmetricKey(size: .bits256)
        do { try store.save(key) } catch let failure as KeychainFailure where failure.status == errSecMissingEntitlement {
            throw XCTSkip("an unsigned test build has no Keychain")
        }
        XCTAssertEqual(try store.read(), key)
        store.delete()
        XCTAssertNil(try store.read())
    }
}
