import Foundation

/// Why a call to damage reports failed, said as the screen needs it. Unlike lost and found, a `409` keeps the
/// server's own sentence: the contract sends one status for several causes (already reported, ten open, a closed
/// report, not yours to withdraw) and only `message` tells them apart. The app shows that message under a common
/// title and never decides anything by comparing its text.
enum DamageReportProblem: Error, Equatable {
    case offline
    /// A `502`, a `504`, a `503` with no `Retry-After` or, in a list, a `404` of the whole route. Never an empty list.
    case unavailable
    /// The service's own `503` (a collision, or the map could not confirm the place): nothing was stored.
    case busy(retryAfterSeconds: Int)
    /// 5 reports in 24 hours or 60 joins an hour: nothing was stored, for the seconds given (nil if unreadable).
    case throttled(retryAfterSeconds: Int?)
    case forbidden
    case conflict(message: String?)
    /// An id the caller cannot see: it never existed or it was dismissed or withdrawn meanwhile.
    case notFound
    case invalid(field: String?, message: String?)
    case signedOut
    case failed

    /// For a **write**: nobody can tell whether it was applied. A `busy`, a `throttled` and a `409` say it was not.
    var outcomeUnknown: Bool { self == .offline || self == .unavailable || self == .failed }

    static func of(status: Int, retryAfter: String?, body: Data?, listing: Bool = false) -> DamageReportProblem {
        let seconds = retryAfter.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 >= 0 ? $0 : nil }
        let read = body.flatMap { try? JSONDecoder().decode(Body.self, from: $0) }
        switch status {
        case 400, 422: return .invalid(field: read?.details?.compactMap(\.field).first, message: read?.message)
        case 401: return .signedOut
        case 403: return .forbidden
        case 404: return listing ? .unavailable : .notFound
        case 409: return .conflict(message: read?.message)
        case 429: return .throttled(retryAfterSeconds: seconds)
        case 502, 504: return .unavailable
        case 503: return seconds.map { .busy(retryAfterSeconds: $0) } ?? .unavailable
        default: return .failed
        }
    }

    private struct Body: Decodable {
        struct Detail: Decodable { let field: String? }
        let message: String?
        let details: [Detail]?
    }

    /// The wait the service asked for, in the unit a person counts in: seconds under a minute, minutes under an hour,
    /// and hours with minutes above that, with no seconds (a window of 24 hours is not counted down by the second).
    static func wait(_ seconds: Int) -> String {
        if seconds <= 1 { return "1 segundo" }
        if seconds < 60 { return "\(seconds) segundos" }
        let minutes = (seconds + 59) / 60
        if minutes < 60 { return minutes == 1 ? "1 minuto" : "\(minutes) minutos" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
