import Foundation
import Observation

/// Everything the semáforo screen draws, joined once: the pensum, the student's statuses, the
/// levels, the lanes and the semester each course is taken in.
struct SemaphoreData: Equatable {
    let semaphore: StudentSemaphore
    let pensum: Pensum
    /// The semesters as drawn, each with its items in the pensum's order.
    let levels: [SemaphoreLevel]
    let items: [SemaphoreItem]
    private let byCode: [String: SemaphoreItem]
    /// What each course asks for, by `pensumItemCode`, in the pensum's order. Only the pensum's own
    /// prerequisites: nothing is inferred from a name or a code.
    let requires: [String: [String]]
    let period: StudentPeriod
    let semesters: [String: Int]
    let layout: LaneLayout
    let links: [CanvasLink]
    let boxes: [CanvasBox]

    /// `source == "TEST"`: the university has not opened SINU, and the app says none of this is real.
    var isTest: Bool { semaphore.isTest }

    init(semaphore: StudentSemaphore, pensum: Pensum, eligible: Set<String>, geometry: CanvasGeometry = CanvasGeometry()) {
        self.semaphore = semaphore
        self.pensum = pensum
        // The original semáforo: no plan moves anything yet. Planear joins it in its own pull request.
        let levels = buildSemaphore(pensum: pensum, semaphore: semaphore, eligible: eligible, plan: nil)
        self.levels = levels
        let items = levels.flatMap(\.items)
        self.items = items
        byCode = Dictionary(items.map { ($0.course.pensumItemCode, $0) }, uniquingKeysWith: { first, _ in first })
        let graph = PrerequisiteGraph(courses: pensum.courses)
        requires = Dictionary(pensum.courses.map { ($0.pensumItemCode, graph.requires($0.pensumItemCode)) }, uniquingKeysWith: { first, _ in first })
        period = studentPeriod(pensum: pensum, semaphore: semaphore)
        semesters = semesterTaken(items: items, period: period)
        let layout = layoutLanes(pensum)
        self.layout = layout
        links = canvasLinks(pensum)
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

/// The semáforo (#131), read-only from SINU: the pensum, the student's statuses and which pending
/// courses can be taken next. The student's plans are not read yet.
@Observable
@MainActor
final class SemaphoreModel {
    private(set) var state: Loadable<SemaphoreData> = .loading
    var colouring: CanvasColouring = .semester
    /// What the student chose, nil until they do: then the screen picks by their accessibility settings.
    var preferredMode: SemaphoreMode?
    /// Where the student was on the canvas, kept for the next time the tab opens.
    var memory: CanvasMemory?

    private let service: SemaphoreService

    init(service: SemaphoreService) {
        self.service = service
    }

    func load() async {
        if case .loaded = state { return }
        await read()
    }

    /// Pull to refresh or a retry. What is drawn stays when the new read fails.
    func reload() async {
        await read(keepingWhatIsShown: true)
    }

    private func read(keepingWhatIsShown: Bool = false) async {
        if !keepingWhatIsShown { state = .loading }
        do {
            let semaphore = try await service.mySemaphore()
            async let pensum = service.pensum(code: semaphore.pensumCode)
            async let eligible = service.myEligible()
            let data = SemaphoreData(
                semaphore: semaphore, pensum: try await pensum,
                eligible: Set(try await eligible.map(\.pensumItemCode))
            )
            state = .loaded(data)
        } catch APIError.notFound {
            state = .none
        } catch let error as APIError {
            if keepingWhatIsShown, case .loaded = state { return }
            state = .failed(error)
        } catch {
            if keepingWhatIsShown, case .loaded = state { return }
            state = .failed(.unreadableResponse)
        }
    }
}
