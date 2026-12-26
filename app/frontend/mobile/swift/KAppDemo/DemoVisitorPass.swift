import Foundation

/// The visitor's day pass (#424): `POST /auth/visitor-passes/{code}/redeem` of `docs/api/auth.openapi.yaml`.
///
/// Three example codes, all well formed:
/// - `KL-V-7K2M-QX9P`, the contract's own: it opens the map for 24 hours, **once**. A second try answers `409`
///   `already-redeemed`, as the service does with a pass that was used.
/// - `KL-V-USED-PASS`: always `409` `already-redeemed`.
/// - `KL-V-LATE-PASS`: always `409` `expired` (a pass stops being redeemable 12 hours after it was issued).
/// Any other code answers `404`.
///
/// **When the first one comes back.** A visitor has no refresh token, and the app does not call `auth/logout` when a
/// visitor leaves, so the demo cannot hear that the visit ended. The pass is redeemable again when the demo starts
/// over, which is: signing out of a person's session (`auth/logout`), signing in as a person (`POST auth/microsoft`) and
/// opening the app again. Leaving the visit alone does not: the pass has been used, and the demo says so.
///
/// The document and the name are personal data: they are checked and dropped, never kept, never logged.
struct DemoVisitorPass {
    static let code = "KL-V-7K2M-QX9P"
    static let usedCode = "KL-V-USED-PASS"
    static let expiredCode = "KL-V-LATE-PASS"

    private let files: DemoFiles
    private var redeemed = false

    init(files: DemoFiles) { self.files = files }

    /// Starts over: the first code can be redeemed again.
    mutating func reset() { redeemed = false }

    /// The answer to a call this type owns, or nil when the call is not one of them.
    mutating func handle(method: String, route: String, body: Data, now: Date) -> DemoResponse? {
        let parts = route.split(separator: "/").map(String.init)
        guard method == "POST", parts.count == 4, parts[0] == "auth", parts[1] == "visitor-passes", parts[3] == "redeem" else { return nil }
        let code = parts[2]
        guard Self.isValid(body) else { return error(400, "Revisa el documento y el nombre: hay un dato que no es válido.", route, now) }
        switch code {
        case Self.code:
            guard !redeemed else { return error(409, "Ese pase ya se usó.", route, now, issue: "already-redeemed") }
            guard let token = files.read("post/auth/visitor-passes/\(Self.code)/redeem.json") else { return error(404, "No existe ese pase.", route, now) }
            redeemed = true
            return DemoResponse(status: 200, body: token)
        case Self.usedCode:
            return error(409, "Ese pase ya se usó.", route, now, issue: "already-redeemed")
        case Self.expiredCode:
            return error(409, "Ese pase venció.", route, now, issue: "expired")
        default:
            return error(404, "No existe ese pase.", route, now)
        }
    }

    /// The contract's `VisitorPassRedemptionRequest`, as `VisitorPassRedemptionRequest.java` checks it: a kind of document, 4 to 20
    /// letters and digits, a name that is not blank and has at most 120 characters.
    private static func isValid(_ body: Data) -> Bool {
        guard let asked = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let type = asked["documentType"] as? String, ["CC", "CE", "TI", "PASAPORTE", "PPT"].contains(type),
              let number = asked["documentNumber"] as? String,
              number.range(of: "^[A-Za-z0-9]{4,20}$", options: .regularExpression) != nil,
              let name = asked["visitorName"] as? String, name.utf16.count <= 120,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return true
    }

    private func error(_ status: Int, _ message: String, _ route: String, _ now: Date, issue: String? = nil) -> DemoResponse {
        let names = [400: "Bad Request", 404: "Not Found", 409: "Conflict"]
        var body: [String: Any] = [
            "timestamp": ISO8601DateFormatter().string(from: now), "status": status, "error": names[status] ?? "Error",
            "message": message, "path": "/" + route,
        ]
        if let issue { body["details"] = [["field": "reason", "issue": issue]] }
        return DemoResponse(status: status, body: (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data())
    }
}
