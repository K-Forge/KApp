import Foundation
import Observation

/// The visitor pass form (#456): the fields, which were left, and how sending went.
///
/// **A lost answer is not a failure.** The code works once and the pass cannot be read again, so after an answer that never
/// came the app does not know whether the pass was used; it says so, and the person may try again. If that try answers
/// `already-redeemed` for the same code, the first one may be what used it, and the notice says to ask reception for another.
///
/// The document and the name are personal data (Ley 1581): they are only in this model's memory, never written anywhere, and
/// `wipe()` empties them when the form closes or the pass is redeemed.
@Observable
@MainActor
final class VisitorPassModel: Identifiable {
    enum Notice: Equatable {
        case problem(VisitorPassProblem)
        /// The code answered "already redeemed" after an earlier try whose answer was lost: that try may have used it.
        case firstTryMayHaveUsedIt
    }

    private(set) var form = VisitorPassForm()
    /// The fields left at least once: from then on they show every error.
    private(set) var left: Set<VisitorPassForm.Field> = []
    private(set) var sending = false
    /// The last answer; nil until the form is sent, and again as soon as it is edited.
    private(set) var notice: Notice?

    private let service: VisitorPassService
    private let onRedeemed: (TokenResponse) async -> Void
    /// The code of a try whose answer was lost, kept only to tell a later "already redeemed" apart.
    private var lostAnswerCode: String?
    /// Which form this is: `wipe()` starts another, and an answer that arrives for an older one writes nothing.
    private var epoch = 0

    init(service: VisitorPassService, onRedeemed: @escaping (TokenResponse) async -> Void) {
        self.service = service
        self.onRedeemed = onRedeemed
    }

    func edit(_ change: (inout VisitorPassForm) -> Void) {
        change(&form)
        notice = nil
    }

    func leave(_ field: VisitorPassForm.Field) { left.insert(field) }

    func shownProblem(_ field: VisitorPassForm.Field) -> VisitorPassForm.Problem? { form.shownProblem(field, left: left.contains(field)) }

    /// Sends the form once. Nothing is sent while it is invalid or a send is under way.
    func submit() async {
        guard !sending, let request = form.request else {
            left = Set(VisitorPassForm.Field.allCases)
            return
        }
        sending = true
        notice = nil
        let code = form.normalisedCode
        let mine = epoch
        defer { if mine == epoch { sending = false } }
        do {
            let token = try await service.redeem(code: code, request: request)
            // A token is always delivered, even if the form was closed meanwhile: the pass is already spent.
            wipe()
            await onRedeemed(token)
        } catch let problem as VisitorPassProblem {
            // The form was emptied while this was on its way: nothing of it may come back (no notice, no memory of the code).
            guard mine == epoch else { return }
            switch problem {
            case .outcomeUnknown: lostAnswerCode = code
            case .alreadyRedeemed where lostAnswerCode == code:
                notice = .firstTryMayHaveUsedIt
                return
            default: break
            }
            notice = .problem(problem)
        } catch {
            guard mine == epoch else { return }
            lostAnswerCode = code
            notice = .problem(.outcomeUnknown(offline: false))
        }
    }

    /// Empties everything personal: the form, what was left, and the memory of a lost answer.
    func wipe() {
        epoch += 1
        sending = false
        form = VisitorPassForm()
        left = []
        notice = nil
        lostAnswerCode = nil
    }
}

/// When a visitor's pass ends, as Mapa says it: "hoy" or "mañana", at `time` (`HH:mm`). A pass lasts 24 hours, so it always
/// ends today or tomorrow.
struct VisitorPassEnd: Equatable {
    let tomorrow: Bool
    let time: String

    init(tomorrow: Bool, time: String) {
        self.tomorrow = tomorrow
        self.time = time
    }

    init(endsAt: Date, now: Date, calendar: Calendar = .current) {
        tomorrow = calendar.startOfDay(for: endsAt) > calendar.startOfDay(for: now)
        let parts = calendar.dateComponents([.hour, .minute], from: endsAt)
        time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
