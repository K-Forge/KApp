import Foundation
import Observation

/// The fields of the report form, so a refusal can be shown under the one it is about.
enum ReportField: Hashable { case category, description, place }

enum ReportIssue: Equatable {
    case categoryMissing
    case descriptionShort, descriptionLong
    case placeMissing
    /// The API's own Spanish sentence for a `400` the form did not catch.
    case server(String?)
}

/// What the person fills in. The place is the map's own codes; nothing here is typed by hand.
struct ReportForm: Equatable {
    var categoryCode: String?
    var description = ""
    var buildingCode: String?
    var floorCode: String?
    var spaceCode: String?

    static let descriptionRange = 10...500
    var trimmedDescription: String { description.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The contract's own checks before anything is sent, so a form that would be refused does not spend one of the five.
    /// Lengths in UTF-16 units, as the service counts.
    func issues() -> [ReportField: ReportIssue] {
        var found: [ReportField: ReportIssue] = [:]
        if categoryCode == nil { found[.category] = .categoryMissing }
        let length = trimmedDescription.utf16.count
        if length < Self.descriptionRange.lowerBound { found[.description] = .descriptionShort }
        else if length > Self.descriptionRange.upperBound { found[.description] = .descriptionLong }
        if buildingCode == nil || (spaceCode != nil && floorCode == nil) { found[.place] = .placeMissing }
        return found
    }

    static func field(named name: String?) -> ReportField? {
        guard let name else { return nil }
        if name.hasPrefix("place") { return .place }
        switch name {
        case "categoryCode": return .category
        case "description": return .description
        default: return nil
        }
    }

    func isSameReport(as other: ReportForm) -> Bool {
        categoryCode == other.categoryCode && trimmedDescription == other.trimmedDescription
            && buildingCode == other.buildingCode && floorCode == other.floorCode && spaceCode == other.spaceCode
    }

    func request() -> CreateReportRequest {
        CreateReportRequest(categoryCode: categoryCode ?? "", description: trimmedDescription,
                            place: PlaceRequest(buildingCode: buildingCode ?? "", floorCode: floorCode, spaceCode: spaceCode))
    }
}

enum ReportSendState: Equatable {
    case editing(issues: [ReportField: ReportIssue] = [:], problem: DamageReportProblem? = nil)
    case sending
    /// The answer was lost and my reports are being read again.
    case checking
    case sent
    /// My reports were read and the new one is not there: only now may the person send again.
    case notSent
    /// They could not be read either: nothing is affirmed and nothing is offered to repeat.
    case unsure
    /// Too many reports or too many changes: nothing was stored, for `waitSeconds`.
    case waiting
}

/// Sending a report. The form's own checks come first; my reports are read before sending and a form that cannot be read
/// is not sent (a lost answer could not be told apart later); a lost answer is confirmed by reading them again, never
/// taken for sent or for failed; from `unsure` nothing is sent, only `recheck()` reads. A `409` or a `503` keeps the text
/// and says the server's sentence; a `429` is a wait, counted with a monotonic clock.
@Observable
@MainActor
final class ReportSendModel {
    private(set) var state: ReportSendState = .editing()
    private(set) var waitSeconds = 0
    /// The wait as it first arrived, so it is announced once and not on every tick.
    private(set) var announcedWait: Int?
    /// The report the server created, for the screen that follows.
    private(set) var created: DamageReport?

    private let service: DamageReportService
    private let nanos: () -> UInt64
    private var waitUntil: UInt64 = 0
    private var unresolved: (before: Set<String>, form: ReportForm)?

    init(service: DamageReportService, nanos: @escaping () -> UInt64 = monotonicNanos) {
        self.service = service
        self.nanos = nanos
    }

    /// The person changes something after a refusal or a failed check: a `409` about a category or a place can be
    /// answered by changing it, so "Enviar" comes back.
    func edit() {
        switch state {
        case .sending, .checking, .sent, .waiting, .unsure: return
        default: state = .editing()
        }
    }

    func send(_ form: ReportForm) async {
        switch state {
        case .sending, .checking, .sent, .waiting, .unsure: return
        default: break
        }
        let issues = form.issues()
        if !issues.isEmpty { state = .editing(issues: issues); return }
        state = .sending
        if let kept = unresolved, !kept.form.isSameReport(as: form) { unresolved = nil }
        let current: Set<String>
        switch await firstPage() {
        case .success(let reports): current = Set(reports.map(\.id))
        case .failure(let problem): state = .editing(problem: problem); return
        }
        // The first attempt arrived after all: it is there, and nothing is sent again.
        if let kept = unresolved, !current.isSubset(of: kept.before) { unresolved = nil; state = .sent; return }
        let before = unresolved?.before ?? current
        do {
            created = try await service.create(form.request())
            unresolved = nil
            state = .sent
        } catch {
            let problem = error as? DamageReportProblem ?? .failed
            if problem.outcomeUnknown {
                state = .checking
                await settle(before: before, form: form)
                return
            }
            switch problem {
            case .conflict:
                // After a lost answer the "no" can be about a report the first send already created (it is now one of my
                // open reports of that category and place): read before saying it. A new id is `sent`; none shows the 409.
                if unresolved != nil { state = .checking; await settle(before: before, form: form, refusal: problem) }
                else { state = .editing(problem: problem) }
            case .invalid(let name, let message):
                if let field = ReportForm.field(named: name) { state = .editing(issues: [field: .server(message)]) }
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

    /// Reads again against the ids from before the unresolved send, and never sends. It ends in `sent`, `notSent` or `unsure`.
    func recheck() async {
        guard state == .unsure, let kept = unresolved else { return }
        state = .checking
        await settle(before: kept.before, form: kept.form)
    }

    /// `refusal`: what a `409` said, shown if the report is still not there.
    private func settle(before: Set<String>, form: ReportForm, refusal: DamageReportProblem? = nil) async {
        switch Arrival.ofNew(before: before, after: try? await firstPage().get().map(\.id)) {
        case .arrived: unresolved = nil; state = .sent
        case .notSeen:
            unresolved = (before, form)
            state = refusal.map { .editing(problem: $0) } ?? .notSent
        case .unknown: unresolved = (before, form); state = .unsure
        }
    }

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

    private func firstPage() async -> Result<[DamageReport], DamageReportProblem> {
        do { return .success(try await service.myReports(cursor: nil, limit: RemoteDamageReportService.pageSize).items) }
        catch { return .failure(error as? DamageReportProblem ?? .failed) }
    }
}
