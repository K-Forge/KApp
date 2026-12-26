import Foundation

/// Where a demo answer comes from.
enum DemoAnswer: Equatable {
    /// A file under `demo/`.
    case file(String)
    /// `204`: signing out and deleting.
    case noContent
    /// Nothing the demo can answer with: `404`, never an invented answer.
    case notFound
}

/// Which file answers which call. Pure, so it is tested without a bundle or a network. It is the
/// Swift twin of Android's `DemoBackend.answerFor` and `directionsAsset`, and the same files serve both.
///
/// Files sit at `<method>/<path>.json`. These calls do not map one to one:
/// - `/api/users/me` picks the profile from the `Prefer` header, as Prism does, so the picker on
///   the login decides who signs in; a `PATCH` answers the same profile;
/// - `GET /api/map/spaces/{room}` is per building, from the `buildingCode` query;
/// - a placement in a plan has ids in its path, and any ids answer with the example plan;
/// - lost and found is read only for now: the list of objects is filtered and paged in `DemoLostFound`, and what
///   changes something (claiming, the delivery code, cancelling) answers `404` until iOS has those screens.
enum DemoRoutes {

    static func answer(method: String, path: String, buildingCode: String?, prefer: String?) -> DemoAnswer {
        let verb = method.lowercased()
        let route = path.split(separator: "/").joined(separator: "/")
        switch route {
        case "auth/logout":
            return .noContent
        case "api/users/me":
            let example = prefer?.components(separatedBy: "example=").dropFirst().first.flatMap { $0.isEmpty ? nil : $0 }
            return .file("get/\(route).\(example ?? "student").json")
        default:
            break
        }
        if route.hasPrefix("api/lost-and-found") {
            // The files of the examples: categories, my claims and what I handed in. The list has its own rule.
            return verb == "get" ? .file("get/\(route).json") : .notFound
        }
        if route.hasPrefix("api/map/spaces/") {
            return .file("get/api/map/spaces/\(buildingCode ?? "")-\(route.split(separator: "/").last ?? "").json")
        }
        if route.range(of: placement, options: .regularExpression) != nil {
            return .file("put/api/semaphore/me/plans/any/placements/any.json")
        }
        if verb == "delete" {
            return .noContent
        }
        return .file("\(verb)/\(route).json")
    }

    /// The file of a room's directions: one per building and room, a second one with the stairs
    /// left out for `stepFree=true`, and, from another building, the walk, which one room has.
    static func directionsFile(
        toBuilding: String?, to: String?, stepFree: Bool, fromBuilding: String?
    ) -> String {
        let suffix = stepFree ? ".stepfree" : (fromBuilding != nil ? ".walk" : "")
        return "get/api/map/directions/\(toBuilding ?? "")-\(to ?? "")\(suffix).json"
    }

    private static let placement = #"^api/semaphore/me/plans/[^/]+/placements/[^/]+$"#
}
