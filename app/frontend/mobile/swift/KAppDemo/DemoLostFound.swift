import Foundation

/// The demo's list of objects in storage (#379, #380): the contract's two example pages joined, then
/// filtered and cut into pages the way the API does, so the filters and "Ver más" can be seen without
/// a server. The cursor is only where the next page starts: the demo keeps no state, and a real cursor
/// is opaque to the app. The Swift twin of Android's `DemoLostFound`, held to the same cases.
enum DemoLostFound {

    /// Small on purpose: the examples hold three objects, and a page of twenty would never show "Ver más".
    /// Android cuts the same way, whatever `limit` the app asks for.
    static let pageSize = 2

    static func items(
        firstPage: Data, lastPage: Data, added: [[String: Any]] = [], categoryCode: String?, buildingCode: String?, cursor: String?
    ) -> Data {
        // What was handed in while the app was open is the newest: it goes first.
        let all = (added + [firstPage, lastPage].flatMap(items(in:)))
            .filter { categoryCode == nil || $0["categoryCode"] as? String == categoryCode }
            .filter { buildingCode == nil || ($0["place"] as? [String: Any])?["buildingCode"] as? String == buildingCode }
        let start = cursor.flatMap { $0.hasPrefix("demo-") ? Int($0.dropFirst(5)) : nil }.map { min(max($0, 0), all.count) } ?? 0
        let end = min(start + pageSize, all.count)
        var page: [String: Any] = ["items": Array(all[start..<end])]
        page["nextCursor"] = end < all.count ? "demo-\(end)" : NSNull()
        return (try? JSONSerialization.data(withJSONObject: page, options: [.sortedKeys])) ?? Data()
    }

    static func items(in page: Data) -> [[String: Any]] {
        ((try? JSONSerialization.jsonObject(with: page)) as? [String: Any])?["items"] as? [[String: Any]] ?? []
    }
}
