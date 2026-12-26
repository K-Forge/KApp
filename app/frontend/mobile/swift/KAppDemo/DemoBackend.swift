import Foundation
import OSLog

/// A request as the demo sees it.
struct DemoRequest: Sendable {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]
    let body: Data

    init(_ request: URLRequest) {
        method = request.httpMethod ?? "GET"
        path = request.url?.path ?? ""
        let items = URLComponents(url: request.url ?? URL(fileURLWithPath: "/"), resolvingAgainstBaseURL: false)?.queryItems
        query = Dictionary((items ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        headers = Dictionary(
            (request.allHTTPHeaderFields ?? [:]).map { ($0.key.lowercased(), $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        body = request.httpBody ?? Data()
    }
}

/// What the demo answers with.
struct DemoResponse: Sendable, Equatable {
    var status: Int
    var body: Data
    var headers: [String: String] = ["Content-Type": "application/json"]
}

/// The demo's whole backend: it answers every API call from the files, and never opens a
/// connection. A call it has no file for is `404` with the body the services answer with, and is
/// logged, so a screen shows its "not found" state and the gap is visible to whoever runs it.
actor DemoBackend {
    private let files: DemoFiles
    /// The search, the catalogue of types and any room's detail, out of the same floors the demo draws.
    private let spaces: DemoSpaces
    /// The student's plans, which change while the app runs and start over when the session ends.
    private var plans: DemoPlans
    /// Claims and hand-ins, which change while the app runs and start over when the session ends.
    private var desk: DemoLostFoundDesk
    /// Damage reports, which change while the app runs and start over when the session ends.
    private var damage: DemoDamageReports
    /// The visitor's day pass, which is single use and starts over with the demo.
    private var visitorPass: DemoVisitorPass
    private let log = Logger(subsystem: "co.edu.konradlorenz.kapp", category: "demo")

    init(files: DemoFiles) {
        self.files = files
        spaces = DemoSpaces(files: files)
        plans = DemoPlans(files: files)
        desk = DemoLostFoundDesk(files: files)
        damage = DemoDamageReports(files: files)
        visitorPass = DemoVisitorPass(files: files)
    }

    func answer(_ request: DemoRequest) -> DemoResponse {
        let route = request.path.split(separator: "/").joined(separator: "/")
        if let answer = plans.handle(method: request.method, route: route, body: request.body) { return answer }
        // Signing out ends the session: the demo is as it was the next time.
        if route == "auth/logout" {
            plans = DemoPlans(files: files)
            desk = DemoLostFoundDesk(files: files)
            damage = DemoDamageReports(files: files)
            visitorPass.reset()
        }
        // Signing in as a person ends any visit: the visitor's pass is not used any more.
        if request.method == "POST", route == "auth/microsoft" { visitorPass.reset() }
        if let answer = visitorPass.handle(method: request.method, route: route, body: request.body, now: AppClock.now()) { return answer }
        if let answer = damage.handle(method: request.method, route: route, query: request.query, body: request.body, now: AppClock.now()) {
            return answer
        }
        if let answer = desk.handle(
            method: request.method, route: route, body: request.body,
            now: AppClock.now(), days: lostFoundDays(), publicItems: publicItems()
        ) {
            var shifted = answer
            shifted.body = onTheDemoDay(answer.body)
            return shifted
        }
        if request.method == "GET" {
            switch route {
            case "api/map/spaces/search":
                return DemoResponse(status: 200, body: spaces.search(
                    query: request.query["q"],
                    type: request.query["type"],
                    page: request.query["page"].flatMap(Int.init) ?? 0,
                    size: request.query["size"].flatMap(Int.init) ?? 20
                ))
            case "api/map/space-types":
                return DemoResponse(status: 200, body: spaces.types())
            case "api/lost-and-found/items":
                if let first = files.read("get/api/lost-and-found/items.json"),
                   let last = files.read("get/api/lost-and-found/items.next.json") {
                    return DemoResponse(status: 200, body: onTheDemoDay(DemoLostFound.items(
                        firstPage: first, lastPage: last, added: desk.addedItems,
                        categoryCode: request.query["categoryCode"],
                        buildingCode: request.query["buildingCode"],
                        cursor: request.query["cursor"]
                    )))
                }
            case "api/schedule/me/week":
                // The same classes under the dates of the week asked for.
                if let example = files.read("get/api/schedule/me/week.json"),
                   let week = DemoWeek.answer(example: example, containing: request.query["date"]) {
                    return DemoResponse(status: 200, body: week)
                }
            default:
                break
            }
        }
        let file: DemoAnswer
        if request.method == "GET", route == "api/map/directions" {
            file = .file(DemoRoutes.directionsFile(
                toBuilding: request.query["toBuilding"],
                to: request.query["to"],
                stepFree: request.query["stepFree"] == "true",
                fromBuilding: request.query["fromBuilding"]
            ))
        } else {
            file = DemoRoutes.answer(
                method: request.method,
                path: request.path,
                buildingCode: request.query["buildingCode"],
                prefer: request.headers["prefer"]
            )
        }
        switch file {
        case .noContent:
            return DemoResponse(status: 204, body: Data())
        case .file(let path):
            if let data = files.read(path) {
                return DemoResponse(status: 200, body: route.hasPrefix("api/lost-and-found") ? onTheDemoDay(data) : data)
            }
            // A room the demo has no file for is still on a floor the demo draws.
            if route.hasPrefix("api/map/spaces/"),
               let room = spaces.detail(buildingCode: request.query["buildingCode"], code: String(route.split(separator: "/").last ?? "")) {
                return DemoResponse(status: 200, body: room)
            }
        case .notFound:
            break
        }
        return notFound(request)
    }

    /// The lost-and-found examples with their dates moved to the demo's day (see `DemoDates`).
    private func onTheDemoDay(_ data: Data) -> Data {
        DemoDates.shifted(data, byDays: lostFoundDays())
    }

    /// How many days the examples move to reach the demo's day.
    private func lostFoundDays() -> Int {
        let examples = ["items", "items.next", "me/claims", "me/handed-in"].compactMap { files.read("get/api/lost-and-found/\($0).json") }
        return DemoDates.days(newestIn: examples, now: AppClock.now())
    }

    /// Every object in the list as the examples carry it, with what was handed in first.
    private func publicItems() -> [[String: Any]] {
        desk.addedItems + ["items", "items.next"].flatMap { name in
            files.read("get/api/lost-and-found/\(name).json").map(DemoLostFound.items(in:)) ?? []
        }
    }

    private func notFound(_ request: DemoRequest) -> DemoResponse {
        log.warning("The demo has no answer for \(request.method, privacy: .public) \(request.path, privacy: .public)")
        let body = #"{"status":404,"error":"Not Found","path":"\#(request.path)"}"#
        return DemoResponse(status: 404, body: Data(body.utf8))
    }
}
