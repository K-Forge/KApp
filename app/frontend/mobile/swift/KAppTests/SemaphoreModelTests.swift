import XCTest
@testable import KApp

@MainActor
final class SemaphoreModelTests: XCTestCase {

    private func model(
        semaphore: Result<StudentSemaphore, APIError>, eligible: [PensumCourse] = [], source: String = "TEST"
    ) -> SemaphoreModel {
        let stub = StubSemaphore()
        stub.semaphore = semaphore
        stub.eligible = .success(eligible)
        stub.pensums["T"] = fixturePensum(
            fixtureCourse("a", 1), fixtureCourse("b", 2, requires: ["a"]), fixtureCourse("c", 3, requires: ["b"])
        )
        return SemaphoreModel(service: stub)
    }

    private func student(source: String = "TEST") -> StudentSemaphore {
        StudentSemaphore(
            programCode: "P", pensumCode: "T", currentLevel: 2, source: source, readAt: "x",
            courses: [fixtureEntry("a", "PASSED", period: "20261"), fixtureEntry("b", "IN_PROGRESS", period: "20262")]
        )
    }

    func testItJoinsThePensumTheStatusesAndWhatCanBeTakenNext() async throws {
        let m = model(semaphore: .success(student()), eligible: [fixtureCourse("c", 3)])
        await m.load()
        guard case .loaded(let data) = m.state else { return XCTFail("not loaded: \(m.state)") }
        XCTAssertEqual(data.items.map(\.status), [.passed, .inProgress, .eligible])
        XCTAssertEqual(data.semesters, ["a": 1, "b": 2, "c": 3])
        XCTAssertEqual(data.links, [CanvasLink(from: "a", to: "b"), CanvasLink(from: "b", to: "c")])
    }

    func testAPendingCourseThatIsNotEligibleIsBlocked() async throws {
        let m = model(semaphore: .success(student()))
        await m.load()
        guard case .loaded(let data) = m.state else { return XCTFail() }
        XCTAssertEqual(data.item("c")?.status, .blocked)
    }

    func testTestDataSaysItIsNotReal() async {
        let test = model(semaphore: .success(student(source: "TEST")))
        await test.load()
        guard case .loaded(let a) = test.state else { return XCTFail() }
        XCTAssertTrue(a.isTest)
        let real = model(semaphore: .success(student(source: "SINU")))
        await real.load()
        guard case .loaded(let b) = real.state else { return XCTFail() }
        XCTAssertFalse(b.isTest)
    }

    func testEveryBoxSitsInItsOwnColumnAndRow() async {
        let m = model(semaphore: .success(student()))
        await m.load()
        guard case .loaded(let data) = m.state else { return XCTFail() }
        let geometry = CanvasGeometry()
        let b = data.boxes.first { $0.code == "b" }
        XCTAssertEqual(b?.left, geometry.left(level: 2))
        XCTAssertEqual(b?.top, geometry.top(row: data.layout.rows["b"] ?? -1))
    }

    func testNoRecordInSinuIsAStateNotAnError() async {
        let m = model(semaphore: .failure(.notFound))
        await m.load()
        XCTAssertEqual(m.state, .none)
    }

    func testAFailedReadIsShownAndRetried() async {
        let m = model(semaphore: .failure(.offline))
        await m.load()
        XCTAssertEqual(m.state, .failed(.offline))
    }

    func testARefreshThatFailsKeepsWhatWasDrawn() async {
        let stub = StubSemaphore()
        stub.semaphore = .success(student())
        stub.pensums["T"] = fixturePensum(fixtureCourse("a", 1))
        let m = SemaphoreModel(service: stub)
        await m.load()
        stub.semaphore = .failure(.offline)
        await m.reload()
        guard case .loaded = m.state else { return XCTFail("a bad connection wiped the semáforo") }
    }

    func testTheListGetsEachSemesterWithItsCoursesAndWhatEachOneAsksFor() async {
        let m = model(semaphore: .success(student()))
        await m.load()
        guard case .loaded(let data) = m.state else { return XCTFail() }
        XCTAssertEqual(data.levels.map { $0.items.map(\.course.pensumItemCode) }.prefix(3).map { $0 }, [["a"], ["b"], ["c"]])
        XCTAssertEqual(data.requires["c"], ["b"])
        XCTAssertEqual(data.requires["a"], [])
        XCTAssertEqual(data.levels[0].credits, 3)
    }

    func testTheLastResortIsTheCanvasAndAccessibilityOpensTheList() {
        XCTAssertEqual(SemaphoreMode.effective(preferred: nil, accessibilitySize: false, voiceOver: false), .canvas)
        XCTAssertEqual(SemaphoreMode.effective(preferred: nil, accessibilitySize: true, voiceOver: false), .list)
        XCTAssertEqual(SemaphoreMode.effective(preferred: nil, accessibilitySize: false, voiceOver: true), .list)
    }

    func testTheStudentsOwnChoiceBeatsTheAccessibilityDefault() {
        XCTAssertEqual(SemaphoreMode.effective(preferred: .canvas, accessibilitySize: true, voiceOver: true), .canvas)
        XCTAssertEqual(SemaphoreMode.effective(preferred: .list, accessibilitySize: false, voiceOver: false), .list)
    }

    // MARK: What a tap lights

    func testTappingACourseLightsItsChainAndCountsWhatItOpens() async {
        let m = model(semaphore: .success(student()))
        await m.load()
        guard case .loaded(let data) = m.state else { return XCTFail() }
        XCTAssertEqual(data.chain("b"), ["a", "b", "c"])
        XCTAssertEqual(data.opens("a"), 2)
        XCTAssertEqual(data.opens("c"), 0)
        XCTAssertEqual(data.requiredNames("c"), ["Course b"])
        XCTAssertEqual(data.requiredNames("a"), [])
    }

    func testASelectionIsKeptUntilLetGo() async {
        let m = model(semaphore: .success(student()))
        await m.load()
        m.select("b")
        XCTAssertEqual(m.selected, "b")
        m.select(nil)
        XCTAssertNil(m.selected)
    }

    func testARefreshThatNoLongerHasTheCourseLetsItGo() async {
        let stub = StubSemaphore()
        stub.semaphore = .success(student())
        stub.pensums["T"] = fixturePensum(fixtureCourse("a", 1), fixtureCourse("b", 2))
        let m = SemaphoreModel(service: stub)
        await m.load()
        m.select("b")
        stub.pensums["T"] = fixturePensum(fixtureCourse("a", 1))
        await m.reload()
        XCTAssertNil(m.selected)
    }

    func testTheCardSaysWhatItOpensAndWhatItAsksFor() {
        XCTAssertEqual(SemaphoreStyle.opens(0), "No abre otras materias")
        XCTAssertEqual(SemaphoreStyle.opens(1), "Abre 1 materia")
        XCTAssertEqual(SemaphoreStyle.opens(7), "Abre 7 materias")
        XCTAssertEqual(SemaphoreStyle.requires([]), "No exige otra materia antes")
        XCTAssertEqual(SemaphoreStyle.requires(["Cálculo I", "Física"]), "Exige antes: Cálculo I, Física")
    }

    func testTheCardSummaryHasNoSemesterWhenSinuGaveNone() {
        let item = SemaphoreItem(
            course: fixtureCourse("a", 1), entry: nil, status: .blocked, level: 1, movedFrom: nil,
            chosenElective: nil, areaColor: nil
        )
        XCTAssertEqual(SemaphoreStyle.summary(item, semester: nil), "Bloqueada · 3 créditos")
        XCTAssertEqual(SemaphoreStyle.summary(item, semester: 5), "Bloqueada · 3 créditos · semestre V")
    }
}
