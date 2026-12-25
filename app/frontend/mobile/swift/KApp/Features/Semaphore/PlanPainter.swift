import Foundation

/// How a plan write went.
enum WriteResult: Equatable {
    case ok
    /// The server said no. Its own sentence is not shown: it is not written for a person.
    case refused
    case offline
    case failed

    init(_ error: Error) {
        switch error as? APIError {
        case .offline: self = .offline
        case .badRequest, .unauthorized, .forbidden, .notFound, .conflict: self = .refused
        default: self = .failed
        }
    }
}

/// Everything a tap in Planear decides from, as it is right now.
struct PlanningSnapshot {
    let pensum: Pensum
    let semaphore: StudentSemaphore
    let eligible: Set<String>
    let plans: [AcademicPlan]
}

/// Where the painter reads the plans and writes to them. A write that went through is applied to
/// the plan held before `place` or `reset` return, so the next tap reads it.
@MainActor
protocol PlanStore: AnyObject {
    var planningSnapshot: PlanningSnapshot? { get }
    /// `offered` is what was known of that same choice (a plan's own word that it is no longer in the
    /// bank): it is kept while the bank has not been read, so a move or a Deshacer never forgets it.
    func place(plan: String, course: PensumCourse, level: Int, elective: String?, offered: Bool?) async -> WriteResult
    func reset(plan: String, course: PensumCourse) async -> WriteResult
}

/// One painted course, to take back: the plan it was in, and where it was (`previous` nil is its
/// pensum level).
struct UndoStep: Equatable {
    let planId: String
    let course: PensumCourse
    let previous: Placement?
}

/// What a tap in Planear came to.
enum Painted: Equatable {
    /// The course was already there, or the plan is gone: nothing was written.
    case nothing
    /// A course that does not move says why, by its status.
    case refused(DrawnStatus)
    /// One write, and the line it left in the wrong order, if any.
    case placed(OrderNotice?)
    /// The write did not go through; nothing changed.
    case notSaved(WriteResult)
}

/// First in, first out, one at a time: the lock of the taps.
@MainActor
final class TapQueue {
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func run<T>(_ body: () async -> T) async -> T {
        if busy { await withCheckedContinuation { waiting.append($0) } }
        busy = true
        defer {
            if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
        }
        return await body()
    }
}

/// The taps of Planear, one at a time. Every read that decides what a tap does (the plan, the
/// course, where it was) happens inside the queue, after the tap before it has landed, so two quick
/// taps never act on the same old state. Deshacer is in the same queue as the writes. The undo
/// steps belong to `planId`, the plan being planned: a write that lands after the student left that
/// plan is kept out of the list.
@MainActor
final class PlanPainter {
    private unowned let store: PlanStore
    private let queue = TapQueue()
    private var planId: String?

    /// The steps Deshacer takes back, last one last.
    private(set) var steps: [UndoStep] = []

    init(store: PlanStore) { self.store = store }

    /// The plan being planned from now on (nil for none). Forgets the steps of any other.
    func begin(_ planId: String?) {
        if self.planId == planId { return }
        self.planId = planId
        steps = []
    }

    /// Forgets the steps, keeping the plan: the student is done planning.
    func clear() { steps = [] }

    func paint(plan: String, code: String, level: Int) async -> Painted {
        await queue.run {
            guard let data = store.planningSnapshot, let current = data.plans.first(where: { $0.id == plan }),
                  let item = items(data, plan: current).first(where: { $0.course.pensumItemCode == code })
            else { return .nothing }
            switch paintOutcome(item: item, level: level) {
            case .same: return .nothing
            case .refused(let status): return .refused(status)
            case .place(let level):
                let before = current.placements.first { $0.pensumItemCode == code }
                let result = await store.place(plan: plan, course: item.course, level: level, elective: item.chosenElective?.sinuCode, offered: item.chosenElective?.offered)
                if result != .ok { return .notSaved(result) }
                if planId == plan { steps.append(UndoStep(planId: plan, course: item.course, previous: before)) }
                return .placed(noticeAfter(code: code, plan: plan))
            }
        }
    }

    /// Chooses `elective` for the slot `code` (nil takes it away) where the slot is: moving it is
    /// not required. One step, so Deshacer brings the earlier choice back, an unoffered one too.
    func choose(plan: String, code: String, elective: String?) async -> Painted {
        await queue.run {
            guard let data = store.planningSnapshot, let current = data.plans.first(where: { $0.id == plan }),
                  let item = items(data, plan: current).first(where: { $0.course.pensumItemCode == code })
            else { return .nothing }
            guard item.course.isElectiveSlot, item.status.plannable else { return .refused(item.status) }
            if item.chosenElective?.sinuCode == elective { return .nothing }
            let before = current.placements.first { $0.pensumItemCode == code }
            let result: WriteResult
            if elective == nil && item.movedFrom == nil {
                result = await store.reset(plan: plan, course: item.course)
            } else {
                result = await store.place(plan: plan, course: item.course, level: item.level, elective: elective, offered: nil)
            }
            if result != .ok { return .notSaved(result) }
            if planId == plan { steps.append(UndoStep(planId: plan, course: item.course, previous: before)) }
            return .placed(nil)
        }
    }

    /// Takes back the last step of `plan`; nil when there is none to take back.
    func undo(plan: String) async -> WriteResult? {
        await queue.run {
            guard let step = steps.last, step.planId == plan, planId == plan else { return nil }
            let result: WriteResult
            if let previous = step.previous {
                result = await store.place(plan: plan, course: step.course, level: previous.plannedLevel, elective: previous.electiveSinuCode, offered: previous.electiveOffered)
            } else {
                result = await store.reset(plan: plan, course: step.course)
            }
            if result == .ok, planId == plan { steps.removeLast() }
            return result
        }
    }

    private func items(_ data: PlanningSnapshot, plan: AcademicPlan) -> [SemaphoreItem] {
        buildSemaphore(pensum: data.pensum, semaphore: data.semaphore, eligible: data.eligible, plan: plan).flatMap(\.items)
    }

    private func noticeAfter(code: String, plan id: String) -> OrderNotice? {
        guard let data = store.planningSnapshot, let plan = data.plans.first(where: { $0.id == id }) else { return nil }
        let items = items(data, plan: plan)
        let warnings = orderWarnings(
            items: items, links: canvasLinks(data.pensum), period: studentPeriod(pensum: data.pensum, semaphore: data.semaphore)
        )
        return orderNotice(code: code, items: items, warnings: warnings)
    }
}
