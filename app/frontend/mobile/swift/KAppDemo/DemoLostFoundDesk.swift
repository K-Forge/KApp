import Foundation

/// What the person does in lost and found, kept while the app runs (#424): claiming an object, withdrawing a
/// claim, asking for the code to collect it, and handing an object in. It starts with the example's claims and
/// hand-ins and starts over when the session ends. The rules are the service's (`docs/api/lost-and-found.openapi.yaml`).
///
/// There is no Reception in the demo, so no claim is confirmed or rejected: the example's own claims are one
/// `CONFIRMED` and one `REJECTED`, which is enough to see the code and a closed claim. A new claim stays `PENDING`
/// and can be withdrawn.
///
/// Dates are kept as the example files carry them, and the backend moves everything it answers to the demo's day
/// (`DemoDates`); what is created here is therefore stored `days` earlier than the demo's clock says.
struct DemoLostFoundDesk {
    typealias JSON = [String: Any]

    /// The code of Reception the demo accepts to hand an object in: it has the contract's pattern, and it is
    /// accepted every time, so the form can be tried more than once. Any other code is refused as a wrong one.
    static let handInCode = "K7QM2XRP"
    static let maxOpenClaims = 3
    static let maxClaimsPerItem = 2

    private let files: DemoFiles
    private(set) var claims: [JSON]
    private(set) var handedIn: [JSON]
    /// The public view of what was handed in, newest first, to be listed with the examples.
    private(set) var addedItems: [JSON] = []

    init(files: DemoFiles) {
        self.files = files
        claims = Self.items(files, "get/api/lost-and-found/me/claims.json")
        handedIn = Self.items(files, "get/api/lost-and-found/me/handed-in.json")
    }

    /// The answer to a call this type owns, or nil when the call is not one of them.
    /// `now` is the demo's clock, `days` what the backend adds to every date it answers.
    mutating func handle(method: String, route: String, body: Data, now: Date, days: Int, publicItems: [JSON]) -> DemoResponse? {
        let parts = route.split(separator: "/").map(String.init)
        guard parts.starts(with: ["api", "lost-and-found"]) else { return nil }
        let stored = now.addingTimeInterval(-Double(days) * 86_400)
        let rest = Array(parts.dropFirst(2))
        if method == "GET", rest == ["me", "claims"] {
            return json(200, ["items": claims, "nextCursor": NSNull()])
        }
        if method == "GET", rest == ["me", "handed-in"] {
            return json(200, ["items": handedIn, "nextCursor": NSNull()])
        }
        guard method == "POST" else { return nil }
        if rest.count == 3, rest[0] == "items", rest[2] == "claims" {
            return claim(item: rest[1], body: body, route: route, stored: stored, publicItems: publicItems)
        }
        if rest.count == 4, rest[0] == "me", rest[1] == "claims", rest[3] == "cancel" {
            return cancel(claim: rest[2], route: route, stored: stored)
        }
        if rest.count == 4, rest[0] == "me", rest[1] == "claims", rest[3] == "delivery-code" {
            return deliveryCode(claim: rest[2], route: route, now: now, stored: stored)
        }
        if rest == ["items"] {
            return handIn(body: body, route: route, now: now, days: days, stored: stored)
        }
        return nil
    }

    // MARK: Claims

    private mutating func claim(item id: String, body: Data, route: String, stored: Date, publicItems: [JSON]) -> DemoResponse {
        let asked = (try? JSONSerialization.jsonObject(with: body)) as? JSON
        let text = (asked?["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard (10...500).contains(text.count) else {
            return error(400, "Describe el objeto con tus palabras, entre 10 y 500 letras.", route, stored)
        }
        guard let item = publicItems.first(where: { $0["id"] as? String == id }) else { return error(404, "No encontramos ese objeto.", route, stored) }
        let own = handedIn.contains { $0["id"] as? String == id }
        let reserved = claims.contains { $0["status"] as? String == "CONFIRMED" && ($0["item"] as? JSON)?["id"] as? String == id }
        let open = claims.filter { ["PENDING", "CONFIRMED"].contains($0["status"] as? String ?? "") }.count
        let sent = claims.filter { ($0["item"] as? JSON)?["id"] as? String == id }.count
        guard !own, !reserved, open < Self.maxOpenClaims, sent < Self.maxClaimsPerItem else {
            return error(409, "No puedes reclamar este objeto ahora.", route, stored)
        }
        let at = Self.timestamp(stored)
        let made: JSON = [
            "id": UUID().uuidString.lowercased(), "status": "PENDING", "item": Self.publicView(item),
            "createdAt": at, "updatedAt": at,
        ]
        claims.insert(made, at: 0)
        return json(201, made)
    }

    private mutating func cancel(claim id: String, route: String, stored: Date) -> DemoResponse {
        guard let index = claims.firstIndex(where: { $0["id"] as? String == id }) else { return error(404, "No encontramos ese reclamo.", route, stored) }
        guard ["PENDING", "CONFIRMED"].contains(claims[index]["status"] as? String ?? "") else {
            return error(409, "Ese reclamo ya está cerrado.", route, stored)
        }
        claims[index]["status"] = "CANCELLED"
        claims[index]["updatedAt"] = Self.timestamp(stored)
        return json(200, claims[index])
    }

    private func deliveryCode(claim id: String, route: String, now: Date, stored: Date) -> DemoResponse {
        guard let found = claims.first(where: { $0["id"] as? String == id }) else { return error(404, "No encontramos ese reclamo.", route, stored) }
        guard found["status"] as? String == "CONFIRMED" else { return error(409, "Solo un reclamo confirmado tiene código de entrega.", route, stored) }
        // Ten minutes from the demo's clock: the answer's `Date` is the same clock, so the phone counts what is left from it.
        let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")
        let code = String((0..<8).map { _ in alphabet.randomElement()! })
        var answer = json(201, ["code": code, "expiresAt": Self.timestamp(stored.addingTimeInterval(600))])
        answer.headers["Date"] = Self.httpDate(now)
        return answer
    }

    // MARK: Hand-in

    private mutating func handIn(body: Data, route: String, now: Date, days: Int, stored: Date) -> DemoResponse {
        let asked = (try? JSONSerialization.jsonObject(with: body)) as? JSON
        let code = asked?["handInCode"] as? String ?? ""
        let categoryCode = asked?["categoryCode"] as? String ?? ""
        let text = (asked?["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let place = asked?["place"] as? JSON
        guard code.range(of: "^[A-HJ-KM-NP-Z2-9]{8}$", options: .regularExpression) != nil,
              let category = categories().first(where: { $0["code"] as? String == categoryCode }),
              (5...300).contains(text.count),
              let place = placeView(place),
              let foundAt = (asked?["foundAt"] as? String).flatMap({ ISO8601DateFormatter().date(from: $0) }) else {
            return error(400, "Revisa el formulario: hay un dato que no es válido.", route, stored)
        }
        // The phone sends its own time and the demo lives on another day: the same moment, seen from the demo's clock.
        let found = foundAt.addingTimeInterval(AppClock.offset)
        guard now.timeIntervalSince(found) <= 30 * 86_400, found.timeIntervalSince(now) <= 300 else {
            return error(400, "Cuándo lo encontraste no puede ser de hace más de 30 días ni del futuro.", route, stored)
        }
        guard code == Self.handInCode else { return error(403, "No pudimos validar el código.", route, stored) }

        var campus = Calendar(identifier: .gregorian)
        campus.timeZone = TimeZone(identifier: "America/Bogota")!
        let day = campus.dateComponents([.year, .month, .day], from: found.addingTimeInterval(-Double(days) * 86_400))
        let foundOn = String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
        let id = UUID().uuidString.lowercased()
        let publicItem: JSON = [
            "id": id, "categoryCode": categoryCode, "categoryName": category["name"] as? String ?? categoryCode,
            "place": place, "foundOn": foundOn,
        ]
        var mine = publicItem
        mine["status"] = "IN_STORAGE"
        mine["handedInAt"] = Self.timestamp(stored)
        addedItems.insert(publicItem, at: 0)
        handedIn.insert(mine, at: 0)
        return json(201, mine)
    }

    private func categories() -> [JSON] { Self.items(files, "get/api/lost-and-found/categories.json") }

    /// The place as the lists show it, with the names the map has, or nil when the building, floor or room is not there.
    private func placeView(_ asked: JSON?) -> JSON? {
        guard let building = asked?["buildingCode"] as? String, !building.isEmpty else { return nil }
        let floorCode = (asked?["floorCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let spaceCode = (asked?["spaceCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard files.list("get/api/map/buildings").contains(building) else { return nil }
        guard let floorCode else {
            guard spaceCode == nil else { return nil }
            let name = (try? JSONSerialization.jsonObject(with: files.read("get/api/map/buildings.json") ?? Data())) as? [JSON]
            return ["buildingCode": building, "buildingName": name?.first { $0["code"] as? String == building }?["name"] as? String ?? building,
                    "floorCode": NSNull(), "floorName": NSNull(), "spaceCode": NSNull(), "spaceName": NSNull()]
        }
        guard let data = files.read("get/api/map/buildings/\(building)/floors/\(floorCode).json"),
              let floor = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return nil }
        var spaceName: Any = NSNull()
        if let spaceCode {
            guard let space = (floor["spaces"] as? [JSON])?.first(where: { $0["code"] as? String == spaceCode }) else { return nil }
            spaceName = space["name"] as? String ?? spaceCode
        }
        return [
            "buildingCode": building, "buildingName": floor["buildingName"] as? String ?? building,
            "floorCode": floorCode, "floorName": floor["name"] as? String ?? floorCode,
            "spaceCode": spaceCode.map { $0 as Any } ?? NSNull(), "spaceName": spaceName,
        ]
    }

    // MARK: Pieces

    private static func items(_ files: DemoFiles, _ path: String) -> [JSON] {
        files.read(path).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? JSON }?["items"] as? [JSON] ?? []
    }

    /// What the list shows of an object: nothing of the hand-in's own fields.
    private static func publicView(_ item: JSON) -> JSON {
        item.filter { ["id", "categoryCode", "categoryName", "place", "foundOn"].contains($0.key) }
    }

    private static func timestamp(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

    private static func httpDate(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "GMT")
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return format.string(from: date)
    }

    private func json(_ status: Int, _ value: Any) -> DemoResponse {
        DemoResponse(status: status, body: (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data())
    }

    private func error(_ status: Int, _ message: String, _ route: String, _ stored: Date) -> DemoResponse {
        let names = [400: "Bad Request", 403: "Forbidden", 404: "Not Found", 409: "Conflict"]
        return json(status, [
            "timestamp": Self.timestamp(stored), "status": status, "error": names[status] ?? "Error",
            "message": message, "path": "/" + route,
        ] as JSON)
    }
}
