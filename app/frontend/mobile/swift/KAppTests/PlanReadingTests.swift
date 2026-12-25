import XCTest
@testable import KApp

/// A plan that cannot be read is not a plan that is missing, and a failed write says what happened.
@MainActor
final class PlanReadingTests: XCTestCase {
    private let stub = StubSemaphore()

    private func model() -> SemaphoreModel {
        stub.semaphore = .success(fixtureSemaphore(fixtureEntry("A", "PASSED", period: "20261")))
        stub.pensums["T"] = fixturePensum(fixtureCourse("A", 1), fixtureCourse("B", 2))
        return SemaphoreModel(service: stub)
    }

    func testAPlansReadThatFailsKeepsTheOriginalSemaphoreAndSaysTheyWereNotRead() async {
        stub.plans = .failure(.offline)
        let m = model()
        await m.load()
        guard case .loaded(let data) = m.state else { return XCTFail("\(m.state)") }
        XCTAssertNil(data.plan)
        XCTAssertTrue(m.plansUnread)
        XCTAssertEqual(data.items.count, 2)
    }

    func testAPlans404IsNotANoSemaphore() async {
        stub.plans = .failure(.notFound)
        let m = model()
        await m.load()
        guard case .loaded = m.state else { return XCTFail("\(m.state)") }
        XCTAssertTrue(m.plansUnread)
    }

    func testOnlyTheSemaphores404MeansThereIsNoSemaphore() async {
        let m = model()
        stub.semaphore = .failure(.notFound)
        await m.load()
        XCTAssertEqual(m.state, .none)
    }

    func testPlanearWithPlansNotReadCreatesNothingAndSaysSo() async {
        stub.plans = .failure(.offline)
        let m = model()
        await m.load()
        await m.startPlanning(defaultName: "Mi plan")
        XCTAssertFalse(m.planning)
        XCTAssertEqual(m.notice, .plansUnread)
        XCTAssertEqual(stub.created, 0)
    }

    func testPlanearReadsThePlansAgainAndGoesOnWhenTheyCome() async {
        stub.plans = .failure(.offline)
        let m = model()
        await m.load()
        stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: "T", primary: true, placements: [])])
        await m.startPlanning(defaultName: "Otro")
        XCTAssertTrue(m.planning)
        XCTAssertFalse(m.plansUnread)
        XCTAssertEqual(m.plans.map(\.id), ["p1"])
        XCTAssertEqual(stub.created, 0)
    }

    func testANewPlanFromTheMenuDoesNotCreateOverPlansNotRead() async {
        stub.plans = .failure(.offline)
        let m = model()
        await m.load()
        let made = await m.createPlan(name: "Otro")
        XCTAssertNil(made)
        XCTAssertEqual(m.notice, .plansUnread)
        XCTAssertEqual(stub.created, 0)
    }

    func testCreatingAndDeletingSayWhatHappened() async {
        stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: "T", primary: true, placements: [])])
        let m = model()
        await m.load()
        stub.planError = .offline
        let made = await m.createPlan(name: "Otro")
        XCTAssertNil(made)
        XCTAssertEqual(m.notice, .notSaved(.offline))
        stub.planError = .badRequest("name")
        _ = await m.createPlan(name: "Otro")
        XCTAssertEqual(m.notice, .notSaved(.refused))
        stub.planError = .server(status: 500)
        await m.deletePlan("p1")
        XCTAssertEqual(m.notice, .notSaved(.failed))
        XCTAssertEqual(m.plans.count, 1)
    }

    func testAMissingPensumIsAFailureToRetryNotNoSemaphore() async {
        let m = model()
        stub.pensums["T"] = nil
        await m.load()
        guard case .failed = m.state else { return XCTFail("\(m.state)") }
    }
}
