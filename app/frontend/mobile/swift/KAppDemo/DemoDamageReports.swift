import Foundation

/// Damage reports while the app runs (#424): what the community reported, joining and leaving a report, sending one,
/// the caller's own reports and withdrawing one. It starts with a few examples and starts over when the session ends.
/// The rules are the service's (`docs/api/damage-reports.openapi.yaml`) and no stricter.
///
/// There is no maintenance in the demo, so no report moves by itself: the examples are already in the state they
/// show (reported, validated, in progress, resolved, dismissed) and a new report stays `REPORTED`. The maintenance
/// routes answer `403`, as they do to anybody without `ROLE_MAINTENANCE`.
///
/// The examples carry no names of people and sit in places the map has. Their age is kept in days and read against
/// the demo's clock, so the days they show are always before the demo's day.
struct DemoDamageReports {
    typealias JSON = [String: Any]

    static let maxOpenReports = 10
    static let reportsPerDay = 5
    static let changesPerHour = 60

    private struct Report {
        let id: String
        var status: String
        let categoryCode: String
        let place: JSON
        /// How many days before the demo's day it was sent; `sentAt` takes over for a report made while the app runs.
        let ageDays: Int
        var sentAt: Date?
        var affected: Int
        let mine: Bool
        var affectedByMe: Bool
        let text: String
        let dismissalReason: String?

        var isOpen: Bool { ["REPORTED", "VALIDATED", "IN_PROGRESS"].contains(status) }
    }

    private static let categories: [(code: String, name: String)] = [
        ("LIGHTING", "Iluminación"), ("ELECTRICAL", "Electricidad o tomas"), ("PLUMBING", "Agua o baños"),
        ("FURNITURE", "Mobiliario"), ("DOORS_WINDOWS", "Puertas o ventanas"), ("ELEVATOR", "Ascensor"),
        ("CLIMATE", "Aire o ventilación"), ("EQUIPMENT", "Proyector o equipo"), ("CLEANING", "Aseo"), ("OTHER", "Otro"),
    ]

    private let files: DemoFiles
    private var reports: [Report]
    /// When the caller joined or left a report, to hold them to 60 changes an hour.
    private var changes: [Date] = []

    init(files: DemoFiles) {
        self.files = files
        let places = DemoPlaces(files: files)
        func place(_ building: String, _ floor: String?, _ space: String? = nil) -> JSON {
            places.view(["buildingCode": building, "floorCode": floor ?? NSNull(), "spaceCode": space ?? NSNull()]) ?? [:]
        }
        // Newest first, as the service lists them.
        reports = [
            Report(id: "f2a6c814-3b97-4d05-8e1a-9c7d5b0e3a62", status: "REPORTED", categoryCode: "PLUMBING", place: place("EC", "P2", "P2-BANO-H"),
                   ageDays: 0, sentAt: nil, affected: 2, mine: false, affectedByMe: false,
                   text: "Uno de los lavamanos del baño de hombres no cierra bien y deja el piso mojado.", dismissalReason: nil),
            Report(id: "6b1f3a52-8c4d-4e07-9a3b-5d2e7f8c1a40", status: "REPORTED", categoryCode: "LIGHTING", place: place("EC", "P2"),
                   ageDays: 1, sentAt: nil, affected: 3, mine: true, affectedByMe: true,
                   text: "Las lámparas del pasillo del piso 2, junto a las aulas del ala norte, llevan una semana apagadas.", dismissalReason: nil),
            Report(id: "c93e5d17-2a68-4b4f-8e01-7f6a9d3b2c85", status: "VALIDATED", categoryCode: "ELEVATOR", place: place("EC", "P2", "P2-ASC-BANOS"),
                   ageDays: 2, sentAt: nil, affected: 11, mine: false, affectedByMe: false,
                   text: "El ascensor grande se detiene entre el piso 2 y el 3 y las puertas tardan mucho en abrir.", dismissalReason: nil),
            Report(id: "5e0d9b71-a3c8-4f26-b714-8d2a6c9e1f35", status: "VALIDATED", categoryCode: "FURNITURE", place: place("CPC1", "P1", "P1-CAFETERIA"),
                   ageDays: 4, sentAt: nil, affected: 5, mine: false, affectedByMe: false,
                   text: "Varias sillas de la cafetería tienen las patas flojas y se mueven al sentarse.", dismissalReason: nil),
            Report(id: "8a4e0b36-d1f7-4c52-b9a8-3e6c5d7f2b19", status: "DISMISSED", categoryCode: "FURNITURE", place: place("CPC1", "P1", "P1-CAFETERIA"),
                   ageDays: 5, sentAt: nil, affected: 1, mine: true, affectedByMe: true,
                   text: "Una silla azul de la cafetería está coja desde hace días.",
                   dismissalReason: "Ya hay un reporte abierto de las sillas de la cafetería. Súmate a ese en lugar de enviar otro."),
            Report(id: "1d7a4c80-e5b3-4962-a8f7-0c2b6e9d4f13", status: "IN_PROGRESS", categoryCode: "CLIMATE", place: place("BI", "P3"),
                   ageDays: 9, sentAt: nil, affected: 6, mine: false, affectedByMe: false,
                   text: "El aire acondicionado de la sala de espera gotea sobre las sillas.", dismissalReason: nil),
            Report(id: "3c7f1e92-6d40-4a8b-9e53-b1a0d8c4f627", status: "RESOLVED", categoryCode: "ELECTRICAL", place: place("EC", "P3", "301"),
                   ageDays: 12, sentAt: nil, affected: 4, mine: false, affectedByMe: false,
                   text: "Los tomas del fondo del aula no daban corriente.", dismissalReason: nil),
        ]
    }

    /// The answer to a call this type owns, or nil when the call is not one of them.
    mutating func handle(method: String, route: String, query: [String: String], body: Data, now: Date) -> DemoResponse? {
        let parts = route.split(separator: "/").map(String.init)
        guard parts.starts(with: ["api", "damage-reports"]) else { return nil }
        let rest = Array(parts.dropFirst(2))
        switch (method, rest.count) {
        case ("GET", 1) where rest[0] == "categories":
            return json(200, ["items": Self.categories.map { ["code": $0.code, "name": $0.name] }])
        case ("GET", 1) where rest[0] == "reports":
            return list(query: query, now: now, route: route, mineOnly: false)
        case ("POST", 1) where rest[0] == "reports":
            return create(body: body, route: route, now: now)
        case ("GET", 2) where rest[0] == "me" && rest[1] == "reports":
            return list(query: query, now: now, route: route, mineOnly: true)
        case ("GET", 2) where rest[0] == "reports":
            guard let report = visible(rest[1]) else { return notFound(route, now) }
            return json(200, view(report, now: now))
        case ("PUT", 3) where rest[0] == "reports" && rest[2] == "affected":
            return setAffected(true, id: rest[1], route: route, now: now)
        case ("DELETE", 3) where rest[0] == "reports" && rest[2] == "affected":
            return setAffected(false, id: rest[1], route: route, now: now)
        case ("POST", 3) where rest[0] == "reports" && rest[2] == "withdraw":
            return withdraw(id: rest[1], route: route, now: now)
        default:
            if rest.first == "maintenance" { return error(403, "Solo el equipo de mantenimiento puede hacer esto.", route, now) }
            return nil
        }
    }

    // MARK: Reading

    private func list(query: [String: String], now: Date, route: String, mineOnly: Bool) -> DemoResponse {
        let limit: Int
        if let asked = query["limit"] {
            guard let number = Int(asked), (1...50).contains(number) else { return error(400, "El límite debe estar entre 1 y 50.", route, now) }
            limit = number
        } else {
            limit = 20
        }
        let statuses = ["REPORTED", "VALIDATED", "IN_PROGRESS", "RESOLVED"] + (mineOnly ? ["DISMISSED", "WITHDRAWN"] : [])
        let status = query["status"].flatMap { $0.isEmpty ? nil : $0 }
        if let status, !statuses.contains(status) { return error(400, "Ese estado no es válido.", route, now) }
        let building = query["buildingCode"].flatMap { $0.isEmpty ? nil : $0 }
        let floor = query["floorCode"].flatMap { $0.isEmpty ? nil : $0 }
        let space = query["spaceCode"].flatMap { $0.isEmpty ? nil : $0 }
        let category = query["categoryCode"].flatMap { $0.isEmpty ? nil : $0 }
        if mineOnly == false {
            if floor != nil, building == nil { return error(400, "Para filtrar por piso hace falta el edificio.", route, now) }
            if space != nil, floor == nil { return error(400, "Para filtrar por espacio hace falta el piso.", route, now) }
        }
        let key = [status, category, building, floor, space].map { $0 ?? "" }.joined(separator: "|")
        var start = 0
        if let cursor = query["cursor"] {
            guard let data = Data(base64Encoded: cursor), let text = String(data: data, encoding: .utf8),
                  let bar = text.firstIndex(of: "|"), let offset = Int(text[..<bar]), offset >= 0,
                  String(text[text.index(after: bar)...]) == key else {
                return error(400, "El cursor no es válido para esta búsqueda.", route, now)
            }
            start = offset
        }
        let matching = reports.filter { report in
            if mineOnly {
                guard report.mine else { return false }
            } else {
                // The lists of everybody never hold a dismissed or a withdrawn report, not even the caller's.
                guard report.status != "DISMISSED", report.status != "WITHDRAWN" else { return false }
            }
            if let status { guard report.status == status else { return false } }
            else if !mineOnly, !report.isOpen { return false }
            if let category, report.categoryCode != category { return false }
            if mineOnly { return true }
            let place = report.place
            if let building, place["buildingCode"] as? String != building { return false }
            if let floor, place["floorCode"] as? String != floor { return false }
            if let space, place["spaceCode"] as? String != space { return false }
            return true
        }
        let page = Array(matching.dropFirst(start).prefix(limit))
        let next: Any = start + limit < matching.count ? Data("\(start + limit)|\(key)".utf8).base64EncodedString() : NSNull()
        return json(200, ["items": page.map { view($0, now: now) }, "nextCursor": next])
    }

    // MARK: Sending and withdrawing

    private mutating func create(body: Data, route: String, now: Date) -> DemoResponse {
        let asked = (try? JSONSerialization.jsonObject(with: body)) as? JSON
        let categoryCode = asked?["categoryCode"] as? String ?? ""
        // As the service does (`tidy`): `\r\n`, `\n` and `\t` become one space, then the ends are stripped; length and
        // control characters are checked after that. `\r\n` is one Character in Swift, so it goes first.
        let raw = (asked?["description"] as? String ?? "")
            .replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\r", with: " ")
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let controls = text.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        guard let category = Self.categories.first(where: { $0.code == categoryCode }),
              (10...500).contains(text.utf16.count), !controls,
              let place = DemoPlaces(files: files).view(asked?["place"] as? JSON) else {
            return error(400, "Revisa el formulario: hay un dato que no es válido.", route, now)
        }
        let mine = reports.filter { $0.mine && $0.isOpen }
        guard mine.count < Self.maxOpenReports else {
            return error(409, "Ya tienes 10 reportes abiertos. Espera a que se resuelvan algunos.", route, now)
        }
        // The service refuses in this order: ten open (409), the sixth in 24 hours (429), the same damage again (409).
        let recent = reports.compactMap { $0.mine ? $0.sentAt : nil }.filter { now.timeIntervalSince($0) < 86_400 }.sorted()
        if recent.count >= Self.reportsPerDay, let oldest = recent.first {
            return tooMany(after: oldest.addingTimeInterval(86_400).timeIntervalSince(now), route, now)
        }
        guard !mine.contains(where: { $0.categoryCode == categoryCode && Self.samePlace($0.place, place) }) else {
            return error(409, "Ya tienes un reporte abierto de este daño en este lugar.", route, now)
        }
        let report = Report(id: UUID().uuidString.lowercased(), status: "REPORTED", categoryCode: category.code, place: place,
                            ageDays: 0, sentAt: now, affected: 1, mine: true, affectedByMe: true, text: text, dismissalReason: nil)
        reports.insert(report, at: 0)
        return json(201, view(report, now: now))
    }

    private mutating func withdraw(id: String, route: String, now: Date) -> DemoResponse {
        guard let index = reports.firstIndex(where: { $0.id == id && $0.mine }) else { return notFound(route, now) }
        guard reports[index].status == "REPORTED", reports[index].affected == 1 else {
            return error(409, "Este reporte ya no se puede retirar: otras personas se sumaron o mantenimiento ya lo revisó.", route, now)
        }
        reports[index].status = "WITHDRAWN"
        return json(200, view(reports[index], now: now))
    }

    // MARK: Joining and leaving

    private mutating func setAffected(_ joining: Bool, id: String, route: String, now: Date) -> DemoResponse {
        guard let found = visible(id), let index = reports.firstIndex(where: { $0.id == found.id }) else { return notFound(route, now) }
        let report = reports[index]
        guard report.isOpen else { return error(409, "Este reporte ya está cerrado: su cuenta no cambia.", route, now) }
        guard !report.mine else { return error(409, "Tú enviaste este reporte y ya cuentas en él. Si no lo quieres, retíralo.", route, now) }
        if report.affectedByMe != joining {
            // A repeat that changes nothing is free; a change counts towards the 60 of the last hour.
            changes = changes.filter { now.timeIntervalSince($0) < 3_600 }
            if changes.count >= Self.changesPerHour, let oldest = changes.first {
                return tooMany(after: oldest.addingTimeInterval(3_600).timeIntervalSince(now), route, now)
            }
            changes.append(now)
            reports[index].affectedByMe = joining
            reports[index].affected += joining ? 1 : -1
        }
        return json(200, ["reportId": id, "affectedCount": reports[index].affected, "affectedByMe": reports[index].affectedByMe])
    }

    // MARK: Pieces

    /// A report the caller may see: a dismissed or withdrawn one only if it is theirs.
    private func visible(_ id: String) -> Report? {
        reports.first { $0.id == id && (!["DISMISSED", "WITHDRAWN"].contains($0.status) || $0.mine) }
    }

    private static func samePlace(_ a: JSON, _ b: JSON) -> Bool {
        ["buildingCode", "floorCode", "spaceCode"].allSatisfy { (a[$0] as? String) == (b[$0] as? String) }
    }

    private func view(_ report: Report, now: Date) -> JSON {
        let name = Self.categories.first { $0.code == report.categoryCode }?.name ?? report.categoryCode
        let day = (report.sentAt ?? now.addingTimeInterval(-Double(report.ageDays) * 86_400))
        var campus = Calendar(identifier: .gregorian)
        campus.timeZone = TimeZone(identifier: "America/Bogota")!
        let parts = campus.dateComponents([.year, .month, .day], from: day)
        return [
            "id": report.id, "status": report.status, "categoryCode": report.categoryCode, "categoryName": name,
            "place": report.place,
            "reportedOn": String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0),
            "affectedCount": report.affected, "mine": report.mine, "affectedByMe": report.affectedByMe,
            // The text is the author's alone until maintenance validates the report.
            "description": report.status == "REPORTED" && !report.mine ? NSNull() : report.text as Any,
            "dismissalReason": report.mine ? (report.dismissalReason as Any? ?? NSNull()) : NSNull(),
        ]
    }

    private func json(_ status: Int, _ value: Any) -> DemoResponse {
        DemoResponse(status: status, body: (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data())
    }

    private func error(_ status: Int, _ message: String, _ route: String, _ now: Date) -> DemoResponse {
        let names = [400: "Bad Request", 403: "Forbidden", 404: "Not Found", 409: "Conflict", 429: "Too Many Requests"]
        return json(status, [
            "timestamp": ISO8601DateFormatter().string(from: now), "status": status, "error": names[status] ?? "Error",
            "message": message, "path": "/" + route,
        ] as JSON)
    }

    private func notFound(_ route: String, _ now: Date) -> DemoResponse { error(404, "No encontramos ese reporte.", route, now) }

    private func tooMany(after seconds: TimeInterval, _ route: String, _ now: Date) -> DemoResponse {
        var answer = error(429, "Has hecho muchos intentos. Espera un momento.", route, now)
        answer.headers["Retry-After"] = String(max(1, Int(seconds.rounded(.up))))
        return answer
    }
}
