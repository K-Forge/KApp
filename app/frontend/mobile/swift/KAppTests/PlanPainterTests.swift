import XCTest
@testable import KApp

/// The taps of Planear against the stub, with the same cases as Android's PlanPainterTest, plus the
/// ones that cost it a fix: Deshacer in the same queue as the writes, one write per tap in order,
/// and a failed write leaving the screen on what was saved.
@MainActor
final class PlanPainterTests: XCTestCase {
    private let stub = StubSemaphore()
    private var model: SemaphoreModel!

    override func setUp() async throws {
        stub.semaphore = .success(StudentSemaphore(
            programCode: "P", pensumCode: "T", currentLevel: 2, source: "TEST", readAt: "x",
            courses: [fixtureEntry("A", "PASSED", period: "20261"), fixtureEntry("C", "IN_PROGRESS", period: "20262")]
        ))
        stub.pensums["T"] = fixturePensum(
            fixtureCourse("A", 1), fixtureCourse("C", 2), fixtureCourse("E", 3), fixtureCourse("F", 3),
            fixtureCourse("G", 4, requires: ["F"])
        )
        stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: "T", primary: true, placements: [])])
        model = SemaphoreModel(service: stub)
        await model.load()
        await model.startPlanning(defaultName: "Mi plan")
    }

    private var placements: [Placement] { model.plans.first?.placements ?? [] }
    private func placement(_ code: String, _ level: Int) -> Placement {
        Placement(pensumItemCode: code, plannedLevel: level, electiveSinuCode: nil, electiveOffered: nil)
    }

    func testUndoGoesBackToWhereItWasNotToTheStart() async {
        await model.paint("F", level: 1)
        await model.paint("F", level: 2)
        await model.undoLast()
        XCTAssertEqual(placements, [placement("F", 1)])
        await model.undoLast()
        XCTAssertEqual(placements, [])
        XCTAssertTrue(model.undoSteps.isEmpty)
    }

    func testTwoUndosAtOnceTakeBackTwoStepsNotTheSameOneTwice() async {
        await model.paint("F", level: 1)
        await model.paint("F", level: 2)
        async let first: Void = model.undoLast()
        async let second: Void = model.undoLast()
        _ = await (first, second)
        XCTAssertEqual(placements, [])
        XCTAssertTrue(model.undoSteps.isEmpty)
    }

    func testATapThatDoesNotMoveTheCourseWritesNothingAndSaysWhy() async {
        await model.paint("A", level: 5)
        XCTAssertEqual(model.notice, .refused(.passed))
        await model.paint("C", level: 5)
        XCTAssertEqual(model.notice, .refused(.inProgress))
        model.dismissNotice()
        await model.paint("F", level: 3)
        XCTAssertEqual(model.notice, .same(name: "Course F"))
        XCTAssertEqual(stub.writes, [])
        XCTAssertTrue(model.undoSteps.isEmpty)
    }

    func testAFailedWriteLeavesNoStepAndTheScreenOnWhatWasSaved() async {
        stub.writeError = .offline
        await model.paint("F", level: 1)
        XCTAssertEqual(model.notice, .notSaved(.offline))
        XCTAssertTrue(model.undoSteps.isEmpty)
        XCTAssertEqual(placements, [])
        guard case .loaded(let data) = model.state else { return XCTFail() }
        XCTAssertEqual(data.item("F")?.level, 3)
    }

    func testARefusalIsToldApartFromNoNetwork() async {
        stub.writeError = .badRequest("plannedLevel must be …")
        await model.paint("F", level: 1)
        XCTAssertEqual(model.notice, .notSaved(.refused))
        stub.writeError = .server(status: 500)
        await model.paint("F", level: 1)
        XCTAssertEqual(model.notice, .notSaved(.failed))
    }

    func testQuickTapsWriteOnceEachInOrderAndNoneIsLost() async {
        await withTaskGroup(of: Void.self) { group in
            for level in [4, 5, 6] {
                group.addTask { @MainActor in await self.model.paint("F", level: level) }
                // Each is queued behind the one before it.
                await Task.yield()
            }
        }
        XCTAssertEqual(stub.writes, ["F>4", "F>5", "F>6"])
        XCTAssertEqual(placements, [placement("F", 6)])
        XCTAssertEqual(model.undoSteps.count, 3)
    }

    func testAWriteInFlightWhenThePlanChangesDoesNotLandInTheOtherPlansList() async {
        stub.plans = .success([
            AcademicPlan(id: "p1", name: "Mi plan", pensumCode: "T", primary: true, placements: []),
            AcademicPlan(id: "p2", name: "Otro", pensumCode: "T", primary: false, placements: []),
        ])
        await model.reload()
        let release = AsyncGate()
        stub.inFlight = { await release.wait() }
        let painting = Task { @MainActor in await self.model.paint("F", level: 1) }
        await Task.yield()
        model.showPlan("p2")
        await release.open()
        await painting.value
        XCTAssertTrue(model.undoSteps.isEmpty)
        await model.undoLast()
        XCTAssertEqual(stub.writes, ["F>1"])
    }

    func testLeavingPlanearForgetsTheSteps() async {
        await model.paint("F", level: 1)
        model.stopPlanning()
        XCTAssertTrue(model.undoSteps.isEmpty)
        await model.undoLast()
        XCTAssertEqual(stub.writes, ["F>1"])
    }

    func testPlacingALineOutOfOrderWarnsAndStillWrites() async {
        await model.paint("G", level: 3)
        XCTAssertEqual(placements, [placement("G", 3)])
        guard case .order(.goesFirst(let first)) = model.notice else { return XCTFail("\(String(describing: model.notice))") }
        XCTAssertEqual(first.course.pensumItemCode, "F")
    }

    func testEveryTapIsAnnouncedTheGoodOnesAndARepeatedOneAgain() async {
        await model.paint("F", level: 5)
        let placed = model.announcement
        XCTAssertTrue(placed?.text(canvas: true).contains("«Course F» quedó en el semestre") == true, "\(String(describing: placed))")
        await model.paint("A", level: 5)
        let first = model.announcement
        await model.paint("A", level: 5)
        let second = model.announcement
        XCTAssertEqual(first?.text(canvas: true), second?.text(canvas: true))
        XCTAssertNotEqual(first?.id, second?.id)
        await model.paint("F", level: 5)
        XCTAssertTrue(model.announcement?.text(canvas: true).contains("ya está en ese semestre") == true)
        XCTAssertEqual(model.notice, .same(name: "Course F"))
    }

    /// The model does not decide the words: the same announcement says the line is red on the canvas
    /// and the row is marked in the Lista, which is where VoiceOver opens.
    func testAnOrderWarningIsWordedByTheArrangementAndNeverClaimsALineInTheLista() async throws {
        await model.paint("G", level: 3)
        let said = try XCTUnwrap(model.announcement)
        XCTAssertTrue(said.text(canvas: true).contains("línea quedó en rojo"))
        XCTAssertFalse(said.text(canvas: false).contains("línea"))
        XCTAssertTrue(said.text(canvas: false).contains("triángulo"))
        XCTAssertTrue(said.text(canvas: false).contains("quedó en el semestre"))
    }

    func testTheGoodNoticeIsShownAndUndoIsAnnounced() async throws {
        await model.paint("F", level: 1)
        guard case .placed(let name, _) = model.notice else { return XCTFail("\(String(describing: model.notice))") }
        XCTAssertEqual(name, "Course F")
        let before = model.announcement?.id
        await model.undoLast()
        guard case .undone(let undone, _) = model.notice else { return XCTFail("\(String(describing: model.notice))") }
        XCTAssertEqual(undone, "Course F")
        let said = try XCTUnwrap(model.announcement)
        XCTAssertNotEqual(said.id, before)
        XCTAssertTrue(said.text(canvas: false).hasPrefix("Deshecho: «Course F» volvió"), said.text(canvas: false))
    }

    func testTheFirstUseCreatesThePlan() async {
        stub.plans = .success([])
        let fresh = SemaphoreModel(service: stub)
        await fresh.load()
        await fresh.startPlanning(defaultName: "Mi plan")
        XCTAssertTrue(fresh.planning)
        XCTAssertEqual(fresh.plans.map(\.name), ["Mi plan"])
        XCTAssertEqual(fresh.notice, .planCreated("Mi plan"))
        await fresh.paint("F", level: 5)
        XCTAssertEqual(fresh.plans.first?.placements, [placement("F", 5)])
    }

    func testTheOriginalSemaphoreIsNotPlanned() async {
        await model.paint("F", level: 5)
        model.showOriginal()
        XCTAssertFalse(model.planning)
        guard case .loaded(let data) = model.state else { return XCTFail() }
        XCTAssertNil(data.plan)
        XCTAssertEqual(data.item("F")?.level, 3)
    }
}

/// Holds a write in flight until a test lets it go.
actor AsyncGate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiting.append($0) }
    }
    func open() {
        isOpen = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}
