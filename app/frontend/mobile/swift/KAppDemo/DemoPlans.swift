import Foundation

/// The student's plans in the demo, kept while the app runs (#424): creating one, moving a course and
/// deleting one change what the next read shows. It starts with the example's plans and starts over when
/// the session ends, so every sign-in finds the demo as it was.
///
/// The rules are the contract's (`docs/api/semaphore.openapi.yaml`), applied to the example student: the
/// student is at the highest level with a course `IN_PROGRESS`, or else the level after the highest one
/// with a course `PASSED`; a `PENDING` course cannot be planned before that level; a `FAILED` one goes only to
/// the next period. Those are the only two rules: whether the app lets a passed or in-progress course be
/// moved is the app's business, as in the service.
struct DemoPlans {
    typealias JSON = [String: Any]

    static let maxPerPensum = 10

    private var plans: [JSON]
    private let pensums: [String: [JSON]]
    private let statuses: [String: String]
    private let studentLevel: Int
    private let courseInProgress: Bool

    init(files: DemoFiles) {
        func object(_ path: String) -> JSON? {
            files.read(path).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? JSON }
        }
        plans = files.read("get/api/semaphore/me/plans.json")
            .flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [JSON] } ?? []
        let me = object("get/api/semaphore/me.json")
        let pensumCode = me?["pensumCode"] as? String ?? ""
        var items: [String: [JSON]] = [:]
        if let pensum = object("get/api/catalog/pensums/\(pensumCode).json") {
            items[pensumCode] = pensum["courses"] as? [JSON] ?? []
        }
        pensums = items
        let levelOf = Dictionary(
            (items[pensumCode] ?? []).compactMap { item -> (String, Int)? in
                guard let code = item["pensumItemCode"] as? String, let level = item["level"] as? Int else { return nil }
                return (code, level)
            },
            uniquingKeysWith: { first, _ in first }
        )
        var status: [String: String] = [:]
        var inProgress: [Int] = []
        var passed: [Int] = []
        for course in me?["courses"] as? [JSON] ?? [] {
            guard let code = course["pensumItemCode"] as? String, let state = course["status"] as? String else { continue }
            status[code] = state
            guard let level = levelOf[code] else { continue }
            if state == "IN_PROGRESS" { inProgress.append(level) }
            if state == "PASSED" { passed.append(level) }
        }
        statuses = status
        courseInProgress = !inProgress.isEmpty
        studentLevel = inProgress.max() ?? ((passed.max() ?? 0) + 1)
    }

    /// The answer to a call about plans, or nil when the call is not one.
    mutating func handle(method: String, route: String, body: Data) -> DemoResponse? {
        let parts = route.split(separator: "/").map(String.init)
        guard parts.starts(with: ["api", "semaphore", "me", "plans"]) else { return nil }
        switch (method, parts.count) {
        case ("GET", 4):
            return json(200, Self.primaryFirst(plans))
        case ("POST", 4):
            return create(body, route)
        case ("DELETE", 5):
            return delete(parts[4], route)
        case ("PUT", 7) where parts[5] == "placements":
            return place(plan: parts[4], item: parts[6], body: body, route: route)
        case ("DELETE", 7) where parts[5] == "placements":
            return unplace(plan: parts[4], item: parts[6], route: route)
        default:
            return nil
        }
    }

    // MARK: Plans

    private mutating func create(_ body: Data, _ route: String) -> DemoResponse {
        let asked = (try? JSONSerialization.jsonObject(with: body)) as? JSON
        let name = (asked?["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pensumCode = asked?["pensumCode"] as? String ?? ""
        guard !name.isEmpty, name.count <= 80 else { return error(400, "Dale un nombre al plan, de hasta 80 letras.", route) }
        guard pensums[pensumCode] != nil else {
            return json(404, ["timestamp": Self.timestamp(), "status": 404, "error": "Not Found",
                              "message": "El demo solo conoce el pensum de la estudiante de ejemplo.", "path": "/" + route] as JSON)
        }
        let ofPensum = plans.filter { $0["pensumCode"] as? String == pensumCode }
        guard ofPensum.count < Self.maxPerPensum else {
            return error(409, "Ya tienes \(Self.maxPerPensum) planes para este pensum.", route)
        }
        let now = Self.timestamp()
        let plan: JSON = [
            "id": "demo-\(UUID().uuidString.lowercased())", "name": name, "pensumCode": pensumCode,
            // The first plan for a pensum is the primary one.
            "primary": ofPensum.isEmpty, "placements": [JSON](), "createdAt": now, "updatedAt": now,
        ]
        plans.append(plan)
        return json(201, plan)
    }

    private mutating func delete(_ id: String, _ route: String) -> DemoResponse {
        guard let index = plans.firstIndex(where: { $0["id"] as? String == id }) else { return notFound(route) }
        let removed = plans.remove(at: index)
        // The next one by creation inherits the primary.
        if removed["primary"] as? Bool == true,
           let next = plans.firstIndex(where: { $0["pensumCode"] as? String == removed["pensumCode"] as? String }) {
            plans[next]["primary"] = true
        }
        return DemoResponse(status: 204, body: Data())
    }

    // MARK: Placements

    private mutating func place(plan id: String, item code: String, body: Data, route: String) -> DemoResponse {
        guard let index = plans.firstIndex(where: { $0["id"] as? String == id }) else { return notFound(route) }
        let asked = (try? JSONSerialization.jsonObject(with: body)) as? JSON
        guard let level = asked?["plannedLevel"] as? Int, (1...12).contains(level) else {
            return error(400, "El semestre planeado va de 1 a 12.", route)
        }
        let pensumCode = plans[index]["pensumCode"] as? String ?? ""
        guard let item = pensums[pensumCode]?.first(where: { $0["pensumItemCode"] as? String == code }) else {
            return error(400, "Esa materia no está en el pensum.", route)
        }
        let elective = (asked?["electiveSinuCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        if elective != nil, item["isElectiveSlot"] as? Bool != true {
            return error(400, "Solo un espacio de electiva puede llevar una electiva.", route)
        }
        if let problem = rule(item: code, level: level) { return error(400, problem, route) }

        var placements = plans[index]["placements"] as? [JSON] ?? []
        placements.removeAll { $0["pensumItemCode"] as? String == code }
        // Always kept, even at the course's own level: that is what the service does, and what Deshacer relies on.
        placements.append([
            "pensumItemCode": code, "plannedLevel": level,
            "electiveSinuCode": elective.map { $0 as Any } ?? NSNull(), "electiveOffered": elective == nil ? NSNull() : true,
        ])
        return saved(index, placements)
    }

    private mutating func unplace(plan id: String, item code: String, route: String) -> DemoResponse {
        guard let index = plans.firstIndex(where: { $0["id"] as? String == id }) else { return notFound(route) }
        var placements = plans[index]["placements"] as? [JSON] ?? []
        // Taking back what was never moved is a 404, as in the service.
        guard placements.contains(where: { $0["pensumItemCode"] as? String == code }) else {
            return json(404, ["timestamp": Self.timestamp(), "status": 404, "error": "Not Found",
                              "message": "Esa materia nunca se movió en este plan.", "path": "/" + route] as JSON)
        }
        placements.removeAll { $0["pensumItemCode"] as? String == code }
        return saved(index, placements)
    }

    private mutating func saved(_ index: Int, _ placements: [JSON]) -> DemoResponse {
        plans[index]["placements"] = placements.sorted { ($0["pensumItemCode"] as? String ?? "") < ($1["pensumItemCode"] as? String ?? "") }
        plans[index]["updatedAt"] = Self.timestamp()
        return json(200, plans[index])
    }

    /// Why `level` is not allowed for the course, or nil when it is.
    private func rule(item code: String, level: Int) -> String? {
        switch statuses[code] ?? "PENDING" {
        case "FAILED":
            let next = courseInProgress ? studentLevel + 1 : studentLevel
            return level == next ? nil : "Una materia perdida se repite en el próximo período: el semestre \(next)."
        case "PENDING":
            return level >= studentLevel ? nil : "Una materia pendiente no se puede planear antes del semestre \(studentLevel)."
        default:
            return nil
        }
    }

    // MARK: Answers

    private static func primaryFirst(_ plans: [JSON]) -> [JSON] {
        plans.enumerated().sorted {
            let a = $0.element["primary"] as? Bool == true, b = $1.element["primary"] as? Bool == true
            return a != b ? a : $0.offset < $1.offset
        }.map(\.element)
    }

    private func json(_ status: Int, _ value: Any) -> DemoResponse {
        DemoResponse(status: status, body: (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data())
    }

    private func error(_ status: Int, _ message: String, _ route: String) -> DemoResponse {
        json(status, [
            "timestamp": Self.timestamp(), "status": status, "message": message, "path": "/" + route,
            "error": status == 409 ? "Conflict" : "Bad Request",
        ] as JSON)
    }

    private func notFound(_ route: String) -> DemoResponse {
        json(404, ["timestamp": Self.timestamp(), "status": 404, "error": "Not Found", "message": "No encontramos ese plan.", "path": "/" + route] as JSON)
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: AppClock.now())
    }
}
