import Foundation

/// A floor as the screen gets it: the drawing, and whether it was just read or is the copy kept.
struct FloorReading: Equatable {
    let plan: FloorPlan
    /// Nil when the server just confirmed it. Otherwise the moment this copy was last read: there
    /// was no network, so the screen says it is saved and from when.
    let savedAt: Date?
}

/// The floors the app has read, kept by their `ETag` for as long as the app runs (map 3.6: reads a
/// client can cache). A floor read again is asked with `If-None-Match`: `304` answers with the one
/// already held, and a `200` with the same floor keeps that same copy, so the screen does not
/// redraw, or lose its zoom, for nothing.
///
/// Without a network the last copy read is shown, marked as saved. A floor never read, a `404`
/// and any other server answer are not that: they are said as what they are.
@MainActor
final class FloorRepository {

    private struct Held {
        var etag: String?
        var plan: FloorPlan
        var readAt: Date
    }

    private let map: MapService
    private let now: () -> Date
    private var held: [String: Held] = [:]

    init(map: MapService, now: @escaping () -> Date = Date.init) {
        self.map = map
        self.now = now
    }

    func floor(building: String, floor: String) async throws -> FloorReading {
        let key = "\(building)/\(floor)"
        do {
            return try await read(key: key, building: building, floor: floor, etag: held[key]?.etag)
        } catch APIError.offline {
            guard let kept = held[key] else { throw APIError.offline }
            return FloorReading(plan: kept.plan, savedAt: kept.readAt)
        } catch APIError.notFound {
            held[key] = nil
            throw APIError.notFound
        }
    }

    private func read(key: String, building: String, floor: String, etag: String?) async throws -> FloorReading {
        switch try await map.floor(building: building, floor: floor, etag: etag) {
        case .notModified:
            if let kept = held[key], etag != nil {
                held[key]?.readAt = now()
                return FloorReading(plan: kept.plan, savedAt: nil)
            }
            // A 304 with no copy to stand for it: asked again without an ETag, never an empty floor.
            // A 304 to a request that carried no ETag is not an answer at all.
            guard etag != nil else { throw APIError.unreadableResponse }
            held[key] = nil
            return try await read(key: key, building: building, floor: floor, etag: nil)
        case .fresh(let plan, let etag):
            let keep = held[key]?.plan == plan ? held[key]!.plan : plan
            held[key] = Held(etag: etag, plan: keep, readAt: now())
            return FloorReading(plan: keep, savedAt: nil)
        }
    }
}
