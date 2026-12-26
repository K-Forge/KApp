import Foundation
import Observation

/// The form's fields, so a refusal can be shown under the one it is about. The code is last on screen.
enum HandInField: Hashable { case category, description, place, foundAt, code }

/// What is wrong with one field. `server` carries the API's own Spanish sentence for a `400` the form did not catch.
enum HandInIssue: Equatable {
    case categoryMissing
    case descriptionShort, descriptionLong
    case placeMissing
    case foundInTheFuture, foundTooLongAgo
    case codeShape
    /// One refusal for a code that is wrong, expired or already used: it does not say which, and neither do we.
    case codeRejected
    case server(String?)
}

/// What the person fills in. The code is kept as typed; `normalizedCode` is what is sent.
struct HandInForm: Equatable {
    var code = ""
    var categoryCode: String?
    var description = ""
    var buildingCode: String?
    var floorCode: String?
    var spaceCode: String?
    var foundAt: Date

    static let descriptionRange = 5...300
    static let longestAgo: TimeInterval = 30 * 24 * 3600
    /// The contract accepts up to 5 minutes ahead as a phone clock that runs fast; the form accepts none, so a date in the future is never sent.
    static let alphabet = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    var normalizedCode: String { code.filter { !$0.isWhitespace }.uppercased() }
    var trimmedDescription: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The contract's own checks, before anything is sent: a code is not spent on a form that would be refused, and a wrong
    /// code is not tried against the limited attempts. Lengths in UTF-16 units, as the service counts.
    func issues(now: Date) -> [HandInField: HandInIssue] {
        var found: [HandInField: HandInIssue] = [:]
        if categoryCode == nil { found[.category] = .categoryMissing }
        let length = trimmedDescription.utf16.count
        if length < Self.descriptionRange.lowerBound { found[.description] = .descriptionShort }
        else if length > Self.descriptionRange.upperBound { found[.description] = .descriptionLong }
        if buildingCode == nil || (spaceCode != nil && floorCode == nil) { found[.place] = .placeMissing }
        if foundAt > now { found[.foundAt] = .foundInTheFuture }
        else if now.timeIntervalSince(foundAt) > Self.longestAgo { found[.foundAt] = .foundTooLongAgo }
        let code = normalizedCode
        if code.count != 8 || !code.allSatisfy({ Self.alphabet.contains($0) }) { found[.code] = .codeShape }
        return found
    }

    /// The API's field names, as `details[].field` sends them, to the form's.
    static func field(named name: String?) -> HandInField? {
        guard let name else { return nil }
        if name.hasPrefix("place") { return .place }
        switch name {
        case "handInCode": return .code
        case "categoryCode": return .category
        case "description": return .description
        case "foundAt": return .foundAt
        default: return nil
        }
    }

    /// Whether this is still the object of an earlier send: everything but the code, which may be a new one.
    func isSameObject(as other: HandInForm) -> Bool {
        categoryCode == other.categoryCode && trimmedDescription == other.trimmedDescription && buildingCode == other.buildingCode
            && floorCode == other.floorCode && spaceCode == other.spaceCode && foundAt == other.foundAt
    }

    func request() -> HandInRequest {
        let stamp = ISO8601DateFormatter()
        stamp.timeZone = TimeZone(identifier: "America/Bogota")
        return HandInRequest(
            handInCode: normalizedCode,
            categoryCode: categoryCode ?? "",
            description: trimmedDescription,
            place: PlaceRequest(buildingCode: buildingCode ?? "", floorCode: floorCode, spaceCode: spaceCode),
            foundAt: stamp.string(from: foundAt)
        )
    }
}

enum HandInState: Equatable {
    case editing(issues: [HandInField: HandInIssue] = [:], problem: LostFoundProblem? = nil)
    case sending
    /// The answer was lost and the hand-ins are being read again.
    case checking
    case sent
    /// The list was read and the object is not in it: only now may the person send again.
    case notSent
    /// The list could not be read either: nothing is affirmed and nothing is offered to repeat.
    case unsure
    /// Too many wrong codes: nothing is accepted, even a right code, until the wait ends.
    case waiting
}

extension Arrival {
    /// Whether a hand-in whose answer was lost was applied: an id that was not there before. The same rules as a claim's.
    static func ofHandIn(before: Set<String>?, after: [HandedInItem]?) -> Arrival {
        guard let before, let after else { return .unknown }
        return after.contains { !before.contains($0.id) } ? .arrived : .notSeen
    }
}

/// Handing an object in. The form's own checks come first; the hand-ins are read before sending, and a form
/// that cannot be read is not sent (an answer that is lost could not be told apart later); a lost answer is
/// confirmed by reading them again, never taken for sent or for failed. The code's `403` is one message, a `429`
/// is a wait counted with a monotonic clock, and a `400` goes under the field it names.
@Observable
@MainActor
final class HandInModel {
    private(set) var state: HandInState = .editing()
    /// Seconds of the `429` wait, as state, updated by `tick()`.
    private(set) var waitSeconds = 0
    /// The wait as it first arrived, so it is announced once and not on every tick.
    private(set) var announcedWait: Int?

    private let service: LostFoundService
    private let nanos: () -> UInt64
    private var waitUntil: UInt64 = 0

    init(service: LostFoundService, nanos: @escaping () -> UInt64 = monotonicNanos) {
        self.service = service
        self.nanos = nanos
    }

    /// The person types again after a refusal or a failed check.
    func edit() {
        switch state {
        case .sending, .checking, .sent, .waiting, .unsure: return
        default: state = .editing()
        }
    }

    /// What a send whose answer never came left behind: the ids read before it and the form it was, kept across a
    /// second send and a `recheck()` so a late arrival is still told from an old object. Forgotten when the form
    /// becomes another object, when it is sent, or when the person starts again.
    private var unresolved: (before: Set<String>, form: HandInForm)?

    func send(_ form: HandInForm, now: Date = AppClock.now()) async {
        switch state {
        // `unsure`: the first send may have arrived and its code is spent, so a new one would be refused for an object that is registered. `recheck()` is the only way on.
        case .sending, .checking, .sent, .waiting, .unsure: return
        default: break
        }
        let issues = form.issues(now: now)
        if !issues.isEmpty { state = .editing(issues: issues); return }
        state = .sending
        // The same object as the unresolved attempt keeps that attempt's ids; another object forgets them.
        if let kept = unresolved, !kept.form.isSameObject(as: form) { unresolved = nil }
        let current: Set<String>
        switch await firstPage() {
        case .success(let items): current = Set(items.map(\.id))
        case .failure(let problem): state = .editing(problem: problem); return
        }
        // The first attempt arrived after all: it is there, and nothing is sent again.
        if let kept = unresolved, !current.isSubset(of: kept.before) { unresolved = nil; state = .sent; return }
        let before = unresolved?.before ?? current
        do {
            _ = try await service.handIn(form.request())
            unresolved = nil
            state = .sent
        } catch {
            let problem = error as? LostFoundProblem ?? .failed
            if problem.outcomeUnknown {
                state = .checking
                await settle(before: before, form: form)
                return
            }
            switch problem {
            case .codeRejected:
                // After a lost answer the "no" can be about a code the first send spent: read before saying it.
                if unresolved != nil { state = .checking; await settle(before: before, form: form, refusal: [.code: .codeRejected]) }
                else { state = .editing(issues: [.code: .codeRejected]) }
            case .invalid(let name, let message):
                if let field = HandInForm.field(named: name) { state = .editing(issues: [field: .server(message)]) }
                else { state = .editing(problem: problem) }
            case .throttled(let seconds?) where seconds > 0:
                waitUntil = nanos() &+ UInt64(seconds) * 1_000_000_000
                waitSeconds = seconds
                announcedWait = seconds
                state = .waiting
            default: state = .editing(problem: problem)
            }
        }
    }

    /// Reads the hand-ins again against the ids from before the unresolved send, and never sends: the way on
    /// from "no sabemos". It ends in `sent`, `notSent` or `unsure`.
    func recheck() async {
        guard state == .unsure, let kept = unresolved else { return }
        state = .checking
        await settle(before: kept.before, form: kept.form)
    }

    /// Reads and decides. `refusal`: what a `403` said, shown if the object is still not there.
    private func settle(before: Set<String>, form: HandInForm, refusal: [HandInField: HandInIssue]? = nil) async {
        switch Arrival.ofHandIn(before: before, after: try? await firstPage().get()) {
        case .arrived: unresolved = nil; state = .sent
        case .notSeen:
            unresolved = (before, form)
            state = refusal.map { .editing(issues: $0) } ?? .notSent
        case .unknown:
            unresolved = (before, form)
            state = .unsure
        }
    }

    /// Whole seconds left of the wait, never below zero.
    func secondsLeft() -> Int {
        let now = nanos()
        guard waitUntil > now else { return 0 }
        return Int((waitUntil - now + 999_999_999) / 1_000_000_000)
    }

    /// Called as the screen counts: when the wait is over the form can be sent again.
    func tick() {
        guard state == .waiting else { return }
        waitSeconds = secondsLeft()
        if waitSeconds == 0 { state = .editing() }
    }

    private func firstPage() async -> Result<[HandedInItem], LostFoundProblem> {
        do { return .success(try await service.myHandIns(cursor: nil, limit: RemoteLostFoundService.pageSize).items) }
        catch { return .failure(error as? LostFoundProblem ?? .failed) }
    }
}
