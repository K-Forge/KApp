import Foundation

/// What `POST /auth/visitor-passes/{code}/redeem` takes. The document and the name are personal data: this value is built
/// to be sent and dropped, and has no way to be written down (no `Codable` conformance beyond encoding, nothing logged).
struct VisitorPassRedemptionRequest: Encodable, Equatable {
    let documentType: String
    let documentNumber: String
    let visitorName: String
}

/// Why a redemption did not give a token. Two of them say the pass was surely not used; one says nobody can tell.
enum VisitorPassProblem: Error, Equatable {
    /// `404`: no such code.
    case notFound
    /// `409` with `details[0].issue == "already-redeemed"`. Never told from `expired` by the sentence.
    case alreadyRedeemed
    /// `409` with `details[0].issue == "expired"`: it stopped being redeemable 12 hours after it was issued.
    case expired
    /// `429`, with the wait the service asked for when it said one.
    case throttled(retryAfterSeconds: Int?)
    /// `400`: the server did not take what was sent, with its own sentence when it sent one.
    case invalid(String?)
    /// Any other answer that came and said no (a `409` of another kind, a `401`, a `403`): the pass was not used.
    case rejected
    /// **A lost answer.** The request may have reached the server, and the code works once and cannot be read again: the app
    /// does not know whether the pass was used. `offline` is a connection that failed; otherwise the server answered trouble
    /// (`5xx`) or a `200` that could not be read.
    case outcomeUnknown(offline: Bool)

    static func of(status: Int, retryAfter: String?, body: Data) -> VisitorPassProblem {
        let read = try? JSONDecoder().decode(ErrorBody.self, from: body)
        switch status {
        case 400, 422: return .invalid(read?.message)
        case 404: return .notFound
        case 409:
            switch read?.details?.first?.issue {
            case "already-redeemed": return .alreadyRedeemed
            case "expired": return .expired
            default: return .rejected
            }
        case 429:
            let seconds = retryAfter.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }.flatMap { $0 >= 0 ? $0 : nil }
            return .throttled(retryAfterSeconds: seconds)
        case 500...599: return .outcomeUnknown(offline: false)
        default: return .rejected
        }
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable { let issue: String? }
        let message: String?
        let details: [Detail]?
    }
}

protocol VisitorPassService: Sendable {
    /// Exchanges the code and the document for a 24-hour, map-only token. Throws a `VisitorPassProblem`.
    func redeem(code: String, request: VisitorPassRedemptionRequest) async throws -> TokenResponse
}

/// Public: a visitor has no account, so nothing is sent with the request but the code and the document.
struct RemoteVisitorPassService: VisitorPassService {
    let client: APIClient

    func redeem(code: String, request: VisitorPassRedemptionRequest) async throws -> TokenResponse {
        let encoded = code.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? code
        let answer: RawResponse
        do {
            answer = try await client.rawRequest(.post, "auth/visitor-passes/\(encoded)/redeem", body: request, authenticated: false)
        } catch {
            // The connection failed somewhere: the request may or may not have arrived.
            throw VisitorPassProblem.outcomeUnknown(offline: true)
        }
        guard answer.status == 200 else {
            throw VisitorPassProblem.of(status: answer.status, retryAfter: answer.retryAfter, body: answer.data)
        }
        // A 200 that cannot be read still means the pass was used.
        guard let token = try? JSONDecoder().decode(TokenResponse.self, from: answer.data) else {
            throw VisitorPassProblem.outcomeUnknown(offline: false)
        }
        return token
    }
}
