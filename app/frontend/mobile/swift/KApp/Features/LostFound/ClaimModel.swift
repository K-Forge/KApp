import Foundation
import Observation

/// What a send whose answer never came says once the claims are read again. The only proof that a claim
/// arrived is an id on that object that was not there before the send: a look-alike is not proof, and its
/// state does not matter (Reception may have rejected it already).
enum Arrival: Equatable {
    case arrived
    /// The read worked and it is not there: only now may the screen offer to try again.
    case notSeen
    /// The screen could not tell: nothing may be said, and nothing may be offered to repeat.
    case unknown

    /// `before`: the ids read before the send, or nil if they could not be read. `after`: the first page read now, or nil.
    static func of(itemId: String, before: Set<String>?, after: [MyClaim]?) -> Arrival {
        guard let before, let after else { return .unknown }
        return after.contains { $0.item.id == itemId && !before.contains($0.id) } ? .arrived : .notSeen
    }

    /// The pattern the three kinds of send share (a claim, a hand-in, a damage report): an id that was not there before.
    /// `before`: the ids read before the send, or nil if they could not be read. `after`: the ids read now, or nil.
    static func ofNew(before: Set<String>?, after: [String]?) -> Arrival {
        guard let before, let after else { return .unknown }
        return after.contains { !before.contains($0) } ? .arrived : .notSeen
    }
}

/// Where the claim form stands. The text lives in the screen; nothing here keeps it.
enum ClaimFormState: Equatable {
    /// Ready to type or to send. `tooShort` and `tooLong` are the form's own checks; `problem` is a refusal.
    case editing(tooShort: Bool = false, tooLong: Bool = false, problem: LostFoundProblem? = nil)
    case sending
    /// The answer was lost and the claims are being read again.
    case checking
    case sent
    /// The list was read and the claim is not in it: only now may the person send again.
    case notSent
    /// A second send met a `409` and the list shows an open claim of the caller on this object.
    case alreadyClaimed
    /// The list could not be read either: nothing is affirmed and nothing is offered to repeat.
    case unsure
}

/// Claiming one object. The contract's own limits are checked before anything is sent, a second tap while
/// one send runs is ignored, and an answer that never came is not taken for a failure: the caller's claims
/// are read again, and only a list that was read and does not hold the new claim lets the person send again.
@Observable
@MainActor
final class ClaimModel {
    static let minLength = 10
    static let maxLength = 500

    private(set) var state: ClaimFormState = .editing()
    let itemId: String
    private let service: LostFoundService

    init(service: LostFoundService, itemId: String) {
        self.service = service
        self.itemId = itemId
    }

    /// The person types again after a refusal or a failed check.
    func edit() {
        switch state {
        case .sending, .checking, .sent: return
        default: state = .editing()
        }
    }

    /// The length that counts: after trimming, as the contract counts it.
    /// UTF-16 units, as the service counts (Java's `length()`): an emoji is two, so 500 of them are not 500.
    static func length(_ text: String) -> Int { text.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count }

    func send(_ description: String) async {
        switch state {
        case .sending, .checking, .sent: return
        default: break
        }
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let length = text.utf16.count
        if length < Self.minLength { state = .editing(tooShort: true); return }
        if length > Self.maxLength { state = .editing(tooLong: true); return }
        state = .sending
        // What is there now, so a claim that arrives with a lost answer can be told from an old one. If that
        // cannot be read, nothing was sent yet: say so, keep the text, and let the person try again.
        let before: Set<String>
        switch await firstPage() {
        case .success(let claims): before = Set(claims.map(\.id))
        case .failure(let problem): state = .editing(problem: problem); return
        }
        do {
            _ = try await service.claim(itemId: itemId, description: text)
            state = .sent
        } catch {
            let problem = error as? LostFoundProblem ?? .failed
            if problem.outcomeUnknown {
                state = .checking
                switch Arrival.of(itemId: itemId, before: before, after: try? await firstPage().get()) {
                case .arrived: state = .sent
                case .notSeen: state = .notSent
                case .unknown: state = .unsure
                }
            } else if problem == .conflict {
                // A send that arrived late can make the retry a 409: say so, not a bare refusal.
                let mine = try? await firstPage().get()
                state = mine?.contains { $0.item.id == itemId && $0.state.isOpen } == true ? .alreadyClaimed : .editing(problem: problem)
            } else {
                state = .editing(problem: problem)
            }
        }
    }

    private func firstPage() async -> Result<[MyClaim], LostFoundProblem> {
        do { return .success(try await service.myClaims(cursor: nil, limit: RemoteLostFoundService.pageSize).items) }
        catch { return .failure(error as? LostFoundProblem ?? .failed) }
    }
}
