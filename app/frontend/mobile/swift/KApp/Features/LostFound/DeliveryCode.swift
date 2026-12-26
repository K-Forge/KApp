import Foundation
import Observation

/// A delivery code as the answer carried it. It never prints its code: not in `print`, `dump`, a debugger
/// description or a failed assertion, because a log line is somewhere a code must not be.
struct IssuedCode: Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let code: String
    let expiresAt: Date?
    /// The server's clock when it answered (the `Date` header), so a time left is measured on one clock.
    let serverTime: Date?

    var description: String { "IssuedCode(expiresAt: \(expiresAt.map { String(describing: $0) } ?? "nil"))" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}

/// How long a delivery code lasts, decided from the answer and never from the phone's clock: a phone an
/// hour ahead would show a fresh code as dead, one behind would show a dead code as alive.
enum DeliveryWindow {
    /// The contract: a delivery code is valid for 10 minutes.
    static let valid: TimeInterval = 600

    /// What is left of the code at the moment its answer arrived: the server's `expiresAt` minus the server's
    /// `Date` of that same answer. With either missing (a proxy that drops `Date`, a date that cannot be
    /// read) it is the contract's 10 minutes, which the server counts from issuing. Never negative, never more than 10 minutes.
    static func leftOnArrival(expiresAt: Date?, serverTime: Date?) -> TimeInterval {
        guard let expiresAt, let serverTime else { return valid }
        return min(max(expiresAt.timeIntervalSince(serverTime), 0), valid)
    }
}

/// The two date formats of the answer: `expiresAt` is ISO 8601 and `Date` is an HTTP date.
enum LostFoundDates {
    static func iso(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    static func http(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: text)
    }
}

/// A monotonic clock that keeps counting while the phone sleeps and that no change of the date or time
/// moves, in nanoseconds. `man clock_gettime`: `CLOCK_MONOTONIC_RAW` is a "clock that increments
/// monotonically, tracking the time since an arbitrary point like CLOCK_MONOTONIC. However, this clock is
/// unaffected by frequency or time adjustments"; `CLOCK_UPTIME_RAW` is the one that "does not increment
/// while the system is asleep", and it is described as incrementing "in the same manner as
/// CLOCK_MONOTONIC_RAW" except for that, and `CLOCK_MONOTONIC` "will continue to increment while the
/// system is asleep". A clock that stopped in sleep would make a code look alive longer than it is.
func monotonicNanos() -> UInt64 { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }

/// The delivery code of one claim, shown only after a `201` and only for as long as it lasts. The time is
/// counted with a monotonic clock from the moment the answer arrived, starting from the time the server
/// says is left. The code is dropped when it expires, when `clear()` is called (the screen leaves or the
/// app goes to the background), and with the model. It is kept nowhere else.
@Observable
@MainActor
final class DeliveryModel {
    enum State: Equatable {
        /// Nothing asked, or the code was dropped: there is no code anywhere.
        case idle
        case requesting
        /// Only after a `201`.
        case shown(IssuedCode)
        /// The time ran out: the code is gone and a new one has to be asked for.
        case expired
        /// A `409`: the claim is not confirmed, so there is no code and none is shown.
        case notConfirmed
        case refused(LostFoundProblem)
    }

    private(set) var state: State = .idle
    /// Whole seconds left of the shown code, as state: the screen reads this one, `tick()` updates it.
    private(set) var seconds = 0

    private let service: LostFoundService
    private let nanos: () -> UInt64
    private var leftOnArrival: UInt64 = 0
    private var arrivedAt: UInt64 = 0
    private var generation = 0
    private var asking: Task<Void, Never>?

    init(service: LostFoundService, nanos: @escaping () -> UInt64 = monotonicNanos) {
        self.service = service
        self.nanos = nanos
    }

    /// Asks for a code. A second tap while one is being asked for does nothing; asking again after one is
    /// shown issues a new one and the old one stops working.
    func request(claimId: String) async {
        if state == .requesting { return }
        state = .requesting
        generation += 1
        let mine = generation
        let task = Task { [service] in
            let result: Result<IssuedCode, LostFoundProblem>
            do { result = .success(try await service.issueDeliveryCode(claimId: claimId)) }
            catch { result = .failure(error as? LostFoundProblem ?? .failed) }
            // The person left while it was in flight: that answer is not theirs to see any more.
            guard !Task.isCancelled, mine == self.generation else { return }
            switch result {
            case .success(let issued):
                let left = DeliveryWindow.leftOnArrival(expiresAt: issued.expiresAt, serverTime: issued.serverTime)
                self.leftOnArrival = UInt64(left * 1_000_000_000)
                self.arrivedAt = self.nanos()
                self.seconds = Int(left.rounded(.up))
                self.state = .shown(issued)
            case .failure(.conflict): self.state = .notConfirmed
            case .failure(let problem): self.state = .refused(problem)
            }
        }
        asking = task
        await task.value
    }

    /// Whole seconds left of the shown code, never below zero, or nil when none is shown.
    func secondsLeft() -> Int? {
        guard case .shown = state else { return nil }
        let spent = nanos() &- arrivedAt
        guard leftOnArrival > spent else { return 0 }
        return Int((leftOnArrival - spent + 999_999_999) / 1_000_000_000)
    }

    /// Called as the screen counts: when the time is up the code is dropped.
    func tick() {
        guard case .shown = state else { return }
        let left = secondsLeft() ?? 0
        seconds = left
        if left == 0 { state = .expired }
    }

    /// Drops the code: the screen is leaving or the app is going to the background. A request still in
    /// flight is dropped too, so its answer can never put a code on a screen that is no longer there.
    func clear() {
        generation += 1
        asking?.cancel()
        asking = nil
        switch state {
        case .idle, .notConfirmed, .refused: break
        case .requesting, .shown, .expired: state = .idle
        }
    }
}
