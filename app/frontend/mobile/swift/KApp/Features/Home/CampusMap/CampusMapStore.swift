import Foundation

/// The ground of the campus kept on the phone, with its `ETag`: it almost never changes, so it is not downloaded on
/// every opening. It is the city's plan and holds nothing of the person, so it stays when the session ends. The
/// buildings are not kept here.
struct CampusMapStore {
    struct Saved: Codable, Equatable {
        var ground: CampusGround
        /// Sent back so an unchanged ground is not sent again.
        var etag: String?
    }

    let file: URL

    static let standard = CampusMapStore(
        file: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("campus-map-v2.json")
    )

    /// Nil when nothing is kept. A damaged copy is deleted, to be asked for again.
    func read() -> Saved? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        guard let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            delete()
            return nil
        }
        return saved
    }

    func write(_ saved: Saved) {
        try? JSONEncoder().encode(saved).write(to: file, options: .atomic)
    }

    func delete() {
        try? FileManager.default.removeItem(at: file)
    }
}
