import Foundation
import Observation

/// What is kept of the semáforo for a start without network. The same as Android's `SemaphoreData`.
struct SemaphoreCopy: Codable, Equatable {
    static let name = "semaphore"

    let semaphore: StudentSemaphore
    let pensum: Pensum
    let eligible: Set<String>
    let plans: [AcademicPlan]
}

/// Everything the semáforo screen draws, joined once: the pensum, the student's statuses, the
/// levels, the lanes and the semester each course is taken in.
struct SemaphoreData: Equatable {
    let semaphore: StudentSemaphore
    let pensum: Pensum
    /// The plan these levels are drawn with, nil for the pensum as published.
    let plan: AcademicPlan?
    /// The semesters as drawn, each with its items in the pensum's order.
    let levels: [SemaphoreLevel]
    let items: [SemaphoreItem]
    private let byCode: [String: SemaphoreItem]
    /// What each course asks for, by `pensumItemCode`, in the pensum's order. Only the pensum's own
    /// prerequisites: nothing is inferred from a name or a code.
    let requires: [String: [String]]
    let graph: PrerequisiteGraph
    let period: StudentPeriod
    let semesters: [String: Int]
    let layout: LaneLayout
    let links: [CanvasLink]
    let boxes: [CanvasBox]
    /// Lines the plan left in the wrong order. A warning, never a block: the server's rules decide.
    let warnings: [CanvasLink]
    /// The semesters Planear paints with, each with the credits it holds in this plan.
    let palette: [PaletteEntry]
    /// This semester's elective bank, nil while it has not been read (which is not an empty bank).
    var bank: [ElectiveOffering]?

    /// `source == "TEST"`: the university has not opened SINU, and the app says none of this is real.
    var isTest: Bool { semaphore.isTest }

    init(
        semaphore: StudentSemaphore, pensum: Pensum, eligible: Set<String>, plan: AcademicPlan? = nil,
        geometry: CanvasGeometry = CanvasGeometry()
    ) {
        self.semaphore = semaphore
        self.pensum = pensum
        // With a plan, what it moved is drawn at its level; without one, the original semáforo.
        let levels = buildSemaphore(pensum: pensum, semaphore: semaphore, eligible: eligible, plan: plan)
        self.plan = plan
        self.levels = levels
        let items = levels.flatMap(\.items)
        self.items = items
        byCode = Dictionary(items.map { ($0.course.pensumItemCode, $0) }, uniquingKeysWith: { first, _ in first })
        let graph = PrerequisiteGraph(courses: pensum.courses)
        self.graph = graph
        requires = Dictionary(pensum.courses.map { ($0.pensumItemCode, graph.requires($0.pensumItemCode)) }, uniquingKeysWith: { first, _ in first })
        period = studentPeriod(pensum: pensum, semaphore: semaphore)
        semesters = semesterTaken(items: items, period: period)
        let layout = layoutLanes(pensum)
        self.layout = layout
        let links = canvasLinks(pensum)
        self.links = links
        warnings = orderWarnings(items: items, links: links, period: period)
        palette = planPalette(items: items, period: period, pensumLevels: pensum.levels, plan: plan)
        // A column is the pensum's own level, never a plan's, so a box does not change column.
        boxes = pensum.courses.map {
            CanvasBox(
                code: $0.pensumItemCode, left: geometry.left(level: $0.level),
                top: geometry.top(row: layout.rows[$0.pensumItemCode] ?? 0),
                width: geometry.boxWidth, height: geometry.boxHeight
            )
        }
    }

    func item(_ code: String) -> SemaphoreItem? { byCode[code] }

    /// What a tapped course lights: itself, what it needs and what it opens. Only the pensum's own
    /// prerequisites, so every line that stays lit is one the API gave.
    func chain(_ code: String) -> Set<String> { graph.chain(code) }

    /// "Abre N materias": how many courses come after `code`, each counted once.
    func opens(_ code: String) -> Int { graph.opens(code) }

    /// The names of what `code` asks for, in the pensum's order.
    func requiredNames(_ code: String) -> [String] {
        (requires[code] ?? []).compactMap { item($0)?.displayName }
    }

    /// The credits of a semester column, from the pensum.
    func credits(level: Int) -> Int { pensum.courses.filter { $0.level == level }.reduce(0) { $0 + $1.credits } }
}

/// What colours a box: the semester it is taken in, or what its status is.
enum CanvasColouring: String, CaseIterable, Identifiable {
    case semester, status

    var id: Self { self }
    var title: String { self == .semester ? "Semestre" : "Estado" }
}

/// How the semáforo is shown: the canvas, or the list of every semester.
enum SemaphoreMode: String, CaseIterable, Identifiable {
    case canvas, list

    var id: Self { self }
    var title: String { self == .canvas ? "Lienzo" : "Lista" }

    /// What opens: the student's own choice once they made one, else the Lista when VoiceOver is
    /// on or the text is at an accessibility size, since the canvas keeps one size of text and
    /// reads as a picture. The canvas otherwise.
    static func effective(preferred: SemaphoreMode?, accessibilitySize: Bool, voiceOver: Bool) -> SemaphoreMode {
        preferred ?? (accessibilitySize || voiceOver ? .list : .canvas)
    }
}

/// Which arrangement the grid shows.
enum PlanSelection: Equatable {
    /// The primary plan if there is one, as the contract says the app opens on; else the pensum.
    case standard
    /// The pensum as published: the *Semáforo Original*.
    case original
    case plan(String)
}

/// What VoiceOver is told after a tap. It holds what happened, not the words: the screen words it
/// by the arrangement shown, since only the canvas has lines to turn red. `id` changes with every
/// one, so the same sentence twice in a row is still said twice.
struct PlanAnnouncement: Equatable {
    let id: Int
    let notices: [PlanNotice]

    func text(canvas: Bool) -> String {
        notices.map { $0.text(canvas: canvas) }.joined(separator: " ")
    }
}

/// What Planear tells the student after a tap, in plain words. The screen turns it into text.
enum PlanNotice: Equatable {
    case refused(DrawnStatus)
    case order(OrderNotice)
    case notSaved(WriteResult)
    case planCreated(String)
    /// A course went where it was told: its name and the semester it is in now.
    case placed(name: String, semester: String)
    /// The course was already in that semester.
    case same(name: String)
    /// A step was taken back. No semester when it came back to where the pensum has it.
    case undone(name: String, semester: String?)
    /// The plans could not be read, so nothing was created or changed.
    case plansUnread
    /// An elective was chosen for a slot, or taken away.
    case electiveChosen(slot: String, elective: String)
    case electiveCleared(slot: String)
}

/// The semáforo (#131): the pensum, the student's statuses and which pending courses can be taken
/// next, all read-only from SINU, and the one thing the student writes: their plans. Nothing here
/// changes a status or a grade, because the contract has none: those are SINU's.
///
/// **Plans are applied here, not taken from the answer.** A placement the server accepted is
/// written into the plan already held, which is what a real server answers and the only way a move
/// shows up against mocks that store nothing. A write that fails changes nothing: the screen stays
/// on what was saved, and says so.
@Observable
@MainActor
final class SemaphoreModel: PlanStore {
    private(set) var state: Loadable<SemaphoreData> = .loading
    var colouring: CanvasColouring = .semester
    /// The light that is on in the header, nil with all of them alike.
    var light: SemaphoreLight?
    /// What the student chose, nil until they do: then the screen picks by their accessibility settings.
    var preferredMode: SemaphoreMode?
    /// The course the student tapped, by `pensumItemCode`. Its chain is lit and its card is open.
    private(set) var selected: String?
    /// Where the student was on the canvas, kept for the next time the tab opens.
    var memory: CanvasMemory?

    private(set) var plans: [AcademicPlan] = [] {
        didSet { keep() }
    }
    /// When what is drawn is the kept copy, from when it is.
    private(set) var staleSince: Date?
    /// The plans could not be read: not the same as having none. The original semáforo stays, and
    /// Planear reads them again instead of creating one over plans it has not seen.
    private(set) var plansUnread = false
    private(set) var selection: PlanSelection = .standard
    /// Planear: tapping a course paints it with `pen` instead of selecting it.
    private(set) var planning = false
    /// The pensum level being painted, nil for the first one the palette offers.
    private(set) var pen: Int?
    private(set) var undoSteps: [UndoStep] = []
    private(set) var notice: PlanNotice?
    /// What VoiceOver is told after every tap in Planear, the good ones too. Each has its own `id`,
    /// so the same sentence twice in a row is still said twice.
    private(set) var announcement: PlanAnnouncement?
    private var announced = 0
    /// This semester's elective bank: read when a slot's picker opens, once.
    private(set) var bank: ElectiveBank = .notAsked
    /// The slot whose picker is open, by `pensumItemCode`.
    var electivePicker: String?
    /// A slot just painted with no elective: the panel offers to choose one. Never forced.
    private(set) var electiveToChoose: String?

    private var source: (semaphore: StudentSemaphore, pensum: Pensum, eligible: Set<String>)?
    private let service: SemaphoreService
    private let copies: OfflineCache.Account?
    private var painter: PlanPainter!

    init(service: SemaphoreService, copies: OfflineCache.Account? = nil) {
        self.service = service
        self.copies = copies
        painter = PlanPainter(store: self)
    }

    /// Taps a course, or nothing (empty canvas, the card's close button) to let go.
    func select(_ code: String?) {
        selected = code
    }

    func load() async {
        // The kept copy is read again, in case the network is back.
        if case .loaded = state, staleSince == nil { return }
        await read(keepingWhatIsShown: staleSince != nil)
    }

    /// Pull to refresh or a retry. What is drawn stays when the new read fails.
    func reload() async {
        await read(keepingWhatIsShown: true)
    }

    private func read(keepingWhatIsShown: Bool = false) async {
        if !keepingWhatIsShown { state = .loading }
        do {
            // Only the 404 of the semáforo itself means there is no semáforo (SINU has no record).
            let semaphore = try await service.mySemaphore()
            do {
                async let pensum = service.pensum(code: semaphore.pensumCode)
                async let eligible = service.myEligible()
                source = (semaphore, try await pensum, Set(try await eligible.map(\.pensumItemCode)))
            } catch APIError.notFound {
                // The pensum or the eligible list missing is a failure that can be retried, not "no semáforo".
                throw APIError.server(status: 404)
            }
            staleSince = nil
            await readPlans()
            if case .plan(let id) = selection, !plans.contains(where: { $0.id == id }) { selection = .standard }
            redraw()
            // What was tapped may not be in what was just read.
            if let selected, case .loaded(let data) = state, data.item(selected) == nil { self.selected = nil }
        } catch APIError.notFound {
            copies?.remove(SemaphoreCopy.name)
            state = .none
        } catch let error as APIError {
            // A refusal is an answer: the copy goes and nothing of it stays drawn.
            if error == .forbidden { copies?.remove(SemaphoreCopy.name) }
            if keepingWhatIsShown, case .loaded = state, error != .forbidden { return }
            // A cancelled read comes back as `offline`: it says nothing about the network.
            if error == .offline, !Task.isCancelled, showKept() { return }
            state = .failed(error)
        } catch {
            if keepingWhatIsShown, case .loaded = state { return }
            state = .failed(.unreadableResponse)
        }
    }

    /// Reads the plans. A failure, whatever it is, keeps what was held and says they were not read:
    /// only the 404 of the semáforo itself means there is no semáforo.
    private func readPlans() async {
        do {
            let read = try await service.myPlans()
            plansUnread = false
            plans = read
        } catch {
            plansUnread = true
            keep()
        }
    }

    /// Keeps what was just read. Plans that were not read never replace the kept ones: with no network later the
    /// student would lose sight of them. With another pensum, or nothing kept, nothing is saved.
    private func keep() {
        guard let copies, let source, staleSince == nil else { return }
        var kept = plans
        if plansUnread {
            guard let before = copies.read(SemaphoreCopy.self, from: SemaphoreCopy.name)?.value,
                  before.pensum.pensumCode == source.pensum.pensumCode else { return }
            kept = before.plans
        }
        copies.save(
            SemaphoreCopy(semaphore: source.semaphore, pensum: source.pensum, eligible: source.eligible, plans: kept),
            as: SemaphoreCopy.name
        )
    }

    private func showKept() -> Bool {
        guard let kept = copies?.read(SemaphoreCopy.self, from: SemaphoreCopy.name) else { return false }
        // First, so that drawing the copy does not save it again as if it had just been read.
        staleSince = kept.savedAt
        source = (kept.value.semaphore, kept.value.pensum, kept.value.eligible)
        plans = kept.value.plans
        // Old plans are shown, never decided on: Planear and a new plan read them again first.
        plansUnread = true
        redraw()
        return true
    }

    // MARK: Which plan

    /// The plan the grid is drawn with under `selection`, nil for the pensum as published.
    var shownPlan: AcademicPlan? {
        switch selection {
        case .standard: plans.first(where: \.primary) ?? plans.first
        case .original: nil
        case .plan(let id): plans.first { $0.id == id }
        }
    }

    private func redraw() {
        guard let source else { return }
        var data = SemaphoreData(
            semaphore: source.semaphore, pensum: source.pensum, eligible: source.eligible, plan: shownPlan
        )
        data.bank = bank.offerings
        state = .loaded(data)
    }

    // MARK: Electives

    /// Reads the bank unless it is read or being read. A failed read is tried again by calling this.
    func loadBank() async {
        switch bank {
        case .ready, .loading: return
        case .notAsked, .failed: break
        }
        guard let source else { return }
        bank = .loading
        do {
            bank = .ready(try await service.electives(pensumCode: source.pensum.pensumCode, period: nil))
        } catch {
            bank = .failed
        }
        redraw()
    }

    func openElectivePicker(_ slot: String) {
        electivePicker = slot
        Task { await loadBank() }
    }

    /// Chooses `code` for a slot of the plan shown, or takes it away (nil). The slot stays where it is.
    func chooseElective(_ code: String?, for slot: String) async {
        guard let plan = shownPlan, case .loaded(let data) = state, let item = data.item(slot) else { return }
        // The plan may be the one shown by default, which Planear never began: Deshacer needs it.
        painter.begin(plan.id)
        undoSteps = painter.steps
        let result = await painter.choose(plan: plan.id, code: slot, elective: code)
        undoSteps = painter.steps
        switch result {
        case .nothing: break
        case .refused(let status):
            notice = .refused(status)
            say(.refused(status))
        case .notSaved(let write):
            notice = .notSaved(write)
            say(.notSaved(write))
        case .placed:
            electiveToChoose = nil
            let said: PlanNotice = code.map { .electiveChosen(slot: item.displayName, elective: data.electiveName($0) ?? $0) }
                ?? .electiveCleared(slot: item.displayName)
            notice = said
            say(said)
        }
    }

    func showOriginal() {
        selection = .original
        stopPlanning()
        painter.begin(nil)
        redraw()
    }

    func showPlan(_ id: String) {
        selection = .plan(id)
        painter.begin(id)
        undoSteps = painter.steps
        redraw()
    }

    // MARK: Planear

    /// Starts Planear. It paints on a plan, so with none shown the first plan is, and with no plan
    /// at all one is created, named `defaultName`: the first use creates it. If that cannot be done
    /// the student is not left in Planear: the screen says why.
    func startPlanning(defaultName: String) async {
        planning = true
        selected = nil
        // Every course can be painted: none is left dimmed or out of the list.
        light = nil
        notice = nil
        if plansUnread {
            await readPlans()
            redraw()
            if plansUnread {
                planning = false
                notice = .plansUnread
                say(.plansUnread)
                return
            }
        }
        if let plan = shownPlan {
            painter.begin(plan.id)
            undoSteps = painter.steps
            return
        }
        if let existing = plans.first(where: \.primary) ?? plans.first {
            showPlan(existing.id)
            return
        }
        if let created = await createPlan(name: defaultName) {
            notice = .planCreated(created.name)
            say(.planCreated(created.name))
        } else {
            planning = false
        }
    }

    func stopPlanning() {
        planning = false
        painter.clear()
        undoSteps = painter.steps
        notice = nil
        electiveToChoose = nil
    }

    func choosePen(_ level: Int) { pen = level }

    func dismissNotice() {
        notice = nil
        electiveToChoose = nil
    }

    private func say(_ notices: PlanNotice...) {
        announced += 1
        announcement = PlanAnnouncement(id: announced, notices: notices)
    }

    /// One tap in Planear: `code` to pensum level `level` of the plan shown. Taps queue: none is lost.
    func paint(_ code: String, level: Int) async {
        guard let plan = shownPlan else { return }
        electiveToChoose = nil
        let result = await painter.paint(plan: plan.id, code: code, level: level)
        undoSteps = painter.steps
        let name: String? = { if case .loaded(let data) = state { return data.item(code)?.displayName }; return nil }()
        let semester: String? = { if case .loaded(let data) = state { return data.semesters[code].map(romanSemester) }; return nil }()
        switch result {
        case .nothing:
            if let name {
                notice = .same(name: name)
                say(.same(name: name))
            }
        case .refused(let status):
            notice = .refused(status)
            say(.refused(status))
        case .notSaved(let write):
            notice = .notSaved(write)
            say(.notSaved(write))
        case .placed(let order):
            if case .loaded(let data) = state, let item = data.item(code), data.takesAnElective(item), item.chosenElective == nil {
                electiveToChoose = code
            }
            let placed = PlanNotice.placed(name: name ?? "La materia", semester: semester ?? romanSemester(level))
            if let order {
                // The panel is short: the line says where it went; the announcement says both.
                notice = .order(order)
                say(placed, .order(order))
            } else {
                notice = placed
                say(placed)
            }
        }
    }

    /// Takes back the last painted course.
    func undoLast() async {
        guard let plan = shownPlan, let taken = undoSteps.last?.course,
              let result = await painter.undo(plan: plan.id) else { return }
        undoSteps = painter.steps
        guard result == .ok else {
            notice = .notSaved(result)
            say(.notSaved(result))
            return
        }
        var name = taken.name
        var semester: String?
        if case .loaded(let data) = state {
            name = data.item(taken.pensumItemCode)?.displayName ?? name
            semester = data.semesters[taken.pensumItemCode].map(romanSemester)
        }
        let undone = PlanNotice.undone(name: name, semester: semester)
        notice = undone
        say(undone)
    }

    /// A new plan, shown from now on; nil if it was refused. The notice says so then.
    @discardableResult
    func createPlan(name: String) async -> AcademicPlan? {
        guard let source else { return nil }
        if plansUnread {
            await readPlans()
            redraw()
            if plansUnread {
                notice = .plansUnread
                say(.plansUnread)
                return nil
            }
        }
        do {
            let created = try await service.createPlan(name: name.trimmingCharacters(in: .whitespaces), pensumCode: source.pensum.pensumCode)
            // As the request asked: a new plan has this name and no placements. Mocks answer a
            // fixed example, which is why it replaces by id.
            let plan = AcademicPlan(id: created.id, name: name.trimmingCharacters(in: .whitespaces), pensumCode: created.pensumCode, primary: created.primary, placements: [])
            plans = plans.filter { $0.id != plan.id } + [plan]
            showPlan(plan.id)
            return plan
        } catch {
            notice = .notSaved(WriteResult(error))
            say(.notSaved(WriteResult(error)))
            return nil
        }
    }

    func deletePlan(_ id: String) async {
        do {
            try await service.deletePlan(id: id)
            plans = plans.filter { $0.id != id }
            selection = .standard
            planning = false
            painter.begin(nil)
            undoSteps = painter.steps
            redraw()
        } catch {
            notice = .notSaved(WriteResult(error))
            say(.notSaved(WriteResult(error)))
        }
    }

    // MARK: PlanStore

    var planningSnapshot: PlanningSnapshot? {
        source.map { PlanningSnapshot(pensum: $0.pensum, semaphore: $0.semaphore, eligible: $0.eligible, plans: plans) }
    }

    func place(plan: String, course: PensumCourse, level: Int, elective: String?, offered known: Bool?) async -> WriteResult {
        do {
            _ = try await service.place(planId: plan, itemCode: course.pensumItemCode, level: level, electiveSinuCode: elective)
        } catch {
            return WriteResult(error)
        }
        // Offered, as far as is known: from the bank if it was read, else what the plan said.
        var offered: Bool?
        if let elective {
            offered = bank.offerings.map { $0.contains { $0.sinuCode == elective } } ?? known
        }
        let placement = Placement(
            pensumItemCode: course.pensumItemCode, plannedLevel: level, electiveSinuCode: elective, electiveOffered: offered
        )
        apply(to: plan) { $0.filter { $0.pensumItemCode != course.pensumItemCode } + [placement] }
        return .ok
    }

    func reset(plan: String, course: PensumCourse) async -> WriteResult {
        do {
            _ = try await service.resetPlacement(planId: plan, itemCode: course.pensumItemCode)
        } catch {
            return WriteResult(error)
        }
        apply(to: plan) { $0.filter { $0.pensumItemCode != course.pensumItemCode } }
        return .ok
    }

    private func apply(to planId: String, _ change: ([Placement]) -> [Placement]) {
        plans = plans.map {
            $0.id == planId
                ? AcademicPlan(id: $0.id, name: $0.name, pensumCode: $0.pensumCode, primary: $0.primary, placements: change($0.placements))
                : $0
        }
        redraw()
    }
}
