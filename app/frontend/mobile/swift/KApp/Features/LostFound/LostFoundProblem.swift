import Foundation

/// Why a call to lost and found failed, said as the screen needs it. It keeps apart what the contract
/// keeps apart and, as importantly, keeps together what it keeps together (the same as Android's
/// `LostFoundProblem`):
///
/// - `unavailable` is a `502`, a `504`, a `503` with no `Retry-After` (the gateway's: nothing is behind
///   the route) or, in a list, a `404` of the whole route. It is never an empty list: the app does not
///   know what is in storage.
/// - `busy` is the service's own `503`, which always carries `Retry-After`; nothing was spent.
/// - `codeRejected` is the hand-in's `403`: a wrong, an expired and a used code are one body on purpose.
/// - `conflict` is a `409`, which joins several causes and names none.
enum LostFoundProblem: Error, Equatable {
    /// The request did not reach a server, or its answer never came back.
    case offline
    case unavailable
    case busy(retryAfterSeconds: Int)
    /// Too many wrong codes: nothing is accepted, even a right code, for the seconds given (nil if unreadable).
    case throttled(retryAfterSeconds: Int?)
    case codeRejected
    /// The account may not use this part of KApp.
    case forbidden
    case conflict
    case notFound
    /// A `400`: `field` is the one the API names in `details`, so the form can show the error there;
    /// `message` is the API's own Spanish sentence.
    case invalid(field: String?, message: String?)
    /// The token was refused and could not be renewed.
    case signedOut
    /// Anything else: a `500`, an answer that cannot be read.
    case failed

    /// For a **write**: nobody can tell whether it was applied, because the answer may have been lost on
    /// its way back. The screen then reads the lists again before it says anything or offers to repeat.
    /// A `busy`, a `throttled` or a `codeRejected` is an answer that says it was not.
    var outcomeUnknown: Bool { self == .offline || self == .unavailable || self == .failed }

    /// A refusal as a problem. Pure, so every status the contract names is tested without a network.
    /// `listing` is a read of a list or the categories: a `404` there is the whole route not answering
    /// (a gateway with no service behind), not "no such thing". `codeRefusal` is the hand-in, where a
    /// `403` is the code's.
    static func of(status: Int, retryAfter: String?, body: Data?, listing: Bool = false, codeRefusal: Bool = false) -> LostFoundProblem {
        let seconds = retryAfter.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 >= 0 ? $0 : nil }
        switch status {
        case 400, 422: return invalid(body)
        case 401: return .signedOut
        case 403: return codeRefusal ? .codeRejected : .forbidden
        case 404: return listing ? .unavailable : .notFound
        case 409: return .conflict
        case 429: return .throttled(retryAfterSeconds: seconds)
        case 502, 504: return .unavailable
        // The service's own 503 says when to come back; the gateway's, with nothing behind the route, does not.
        case 503: return seconds.map { .busy(retryAfterSeconds: $0) } ?? .unavailable
        default: return .failed
        }
    }

    private struct Body: Decodable {
        struct Detail: Decodable { let field: String? }
        let message: String?
        let details: [Detail]?
    }

    private static func invalid(_ body: Data?) -> LostFoundProblem {
        let read = body.flatMap { try? JSONDecoder().decode(Body.self, from: $0) }
        return .invalid(field: read?.details?.compactMap(\.field).first, message: read?.message)
    }

    /// "1 segundo", "30 segundos", "2 minutos": the wait the service asked for, in the unit a person counts in.
    static func wait(_ seconds: Int) -> String {
        if seconds <= 1 { return "1 segundo" }
        if seconds <= 60 { return "\(seconds) segundos" }
        let minutes = (seconds + 59) / 60
        return minutes == 1 ? "1 minuto" : "\(minutes) minutos"
    }

    /// The words for a list or a search that could not be read.
    var listMessage: String {
        switch self {
        case .offline: "Sin conexión no podemos mostrar los objetos. Conéctate e inténtalo de nuevo."
        case .unavailable: "Objetos perdidos no está disponible por ahora. Inténtalo más tarde."
        case .busy(let seconds): "Objetos perdidos está ocupado. Inténtalo de nuevo en \(Self.wait(seconds))."
        case .forbidden: "Tu cuenta no puede usar Objetos perdidos."
        case .signedOut: "Tu sesión expiró. Vuelve a ingresar."
        default: "No pudimos consultar los objetos. Inténtalo de nuevo en un momento."
        }
    }
}
