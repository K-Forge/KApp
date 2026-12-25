import XCTest
@testable import KApp

/// Choosing the elective of a slot (#369), with the cases of Android's repository: a bank not read
/// is not an empty bank, a choice no longer offered is kept and said, a slot moves with its choice
/// and Deshacer brings every one back.
@MainActor
final class ElectiveTests: XCTestCase {
    private let stub = StubSemaphore()
    private var model: SemaphoreModel!

    private func offering(_ code: String, slots: [String] = []) -> ElectiveOffering {
        ElectiveOffering(sinuCode: code, name: "Electiva \(code)", credits: 3, weeklyHours: 3, slots: slots)
    }

    private func start(placements: [Placement] = []) async {
        stub.semaphore = .success(StudentSemaphore(
            programCode: "P", pensumCode: "T", currentLevel: 2, source: "TEST", readAt: "x",
            courses: [fixtureEntry("A", "PASSED", period: "20261")]
        ))
        stub.pensums["T"] = fixturePensum(
            fixtureCourse("A", 1), fixtureCourse("F", 3), fixtureCourse("S", 4, elective: true), fixtureCourse("T", 4, elective: true)
        )
        stub.plans = .success([AcademicPlan(id: "p1", name: "Mi plan", pensumCode: "T", primary: true, placements: placements)])
        model = SemaphoreModel(service: stub)
        await model.load()
        await model.startPlanning(defaultName: "Mi plan")
    }

    private var data: SemaphoreData {
        guard case .loaded(let data) = model.state else { fatalError("not loaded") }
        return data
    }

    private var slot: Placement? { model.plans.first?.placements.first { $0.pensumItemCode == "S" } }

    func testABankThatCouldNotBeReadIsNotAnEmptyBank() async {
        await start()
        stub.bankError = .offline
        await model.loadBank()
        XCTAssertEqual(model.bank, .failed)
        XCTAssertNil(data.bank)
        XCTAssertNil(data.offerings(for: "S"))
        stub.bankError = nil
        stub.electiveBank = []
        await model.loadBank()
        XCTAssertEqual(model.bank, .ready([]))
        XCTAssertEqual(data.offerings(for: "S")?.count, 0)
    }

    func testTheBankOffersAnOfferingToTheSlotsItNamesOrToAnyWhenItNamesNone() async {
        await start()
        stub.electiveBank = [offering("1"), offering("2", slots: ["S"]), offering("3", slots: ["T"])]
        await model.loadBank()
        XCTAssertEqual(data.offerings(for: "S")?.map(\.sinuCode), ["1", "2"])
        XCTAssertEqual(data.offerings(for: "T")?.map(\.sinuCode), ["1", "3"])
    }

    func testChoosingAnElectiveDoesNotMoveTheSlot() async {
        await start()
        stub.electiveBank = [offering("1")]
        await model.loadBank()
        await model.chooseElective("1", for: "S")
        XCTAssertEqual(slot?.plannedLevel, 4)
        XCTAssertEqual(slot?.electiveSinuCode, "1")
        XCTAssertEqual(slot?.electiveOffered, true)
        XCTAssertEqual(data.item("S")?.movedFrom, nil)
        XCTAssertEqual(data.electiveText(data.item("S")!), "Electiva 1 · 1")
        guard case .electiveChosen = model.notice else { return XCTFail("\(String(describing: model.notice))") }
    }

    func testTheChoiceTravelsWithTheSlotAndDeshacerBringsItBack() async {
        await start()
        stub.electiveBank = [offering("1")]
        await model.loadBank()
        await model.chooseElective("1", for: "S")
        await model.paint("S", level: 5)
        XCTAssertEqual(slot, Placement(pensumItemCode: "S", plannedLevel: 5, electiveSinuCode: "1", electiveOffered: true))
        await model.undoLast()
        XCTAssertEqual(slot?.plannedLevel, 4)
        XCTAssertEqual(slot?.electiveSinuCode, "1")
        await model.undoLast()
        XCTAssertNil(slot)
    }

    func testTakingTheChoiceAwayLeavesAMovedSlotWhereItIsAndResetsOneThatDidNotMove() async {
        await start()
        stub.electiveBank = [offering("1")]
        await model.loadBank()
        await model.chooseElective("1", for: "S")
        await model.chooseElective(nil, for: "S")
        XCTAssertEqual(stub.writes.last, "S reset")
        XCTAssertNil(slot)
        await model.paint("S", level: 5)
        await model.chooseElective("1", for: "S")
        await model.chooseElective(nil, for: "S")
        XCTAssertEqual(stub.writes.last, "S>5")
        XCTAssertEqual(slot, Placement(pensumItemCode: "S", plannedLevel: 5, electiveSinuCode: nil, electiveOffered: nil))
    }

    func testAChoiceNoLongerOfferedIsKeptSaidAndComesBackWithDeshacer() async {
        await start(placements: [Placement(pensumItemCode: "S", plannedLevel: 5, electiveSinuCode: "9", electiveOffered: false)])
        XCTAssertTrue(data.isNotOffered(data.item("S")!), "said from the plan alone, before the bank is read")
        XCTAssertTrue(data.electiveSpeech(data.item("S")!).contains("Atención"))
        // Moving the slot without reading the bank keeps it: still not offered.
        await model.paint("S", level: 6)
        XCTAssertEqual(slot?.electiveSinuCode, "9")
        XCTAssertEqual(slot?.electiveOffered, false)
        stub.electiveBank = [offering("1")]
        await model.loadBank()
        XCTAssertTrue(data.isNotOffered(data.item("S")!))
        await model.chooseElective("1", for: "S")
        XCTAssertFalse(data.isNotOffered(data.item("S")!))
        await model.undoLast()
        XCTAssertEqual(slot?.electiveSinuCode, "9")
        XCTAssertTrue(data.isNotOffered(data.item("S")!))
    }

    func testOnlyASlotSINUHasNotFilledTakesAnElective() async {
        await start()
        XCTAssertTrue(data.takesAnElective(data.item("S")!))
        XCTAssertFalse(data.takesAnElective(data.item("F")!))
        await model.chooseElective("1", for: "F")
        XCTAssertEqual(stub.writes, [])
    }

    func testPaintingASlotOffersTheChoiceWithoutForcingIt() async {
        await start()
        await model.paint("S", level: 5)
        XCTAssertEqual(model.electiveToChoose, "S")
        await model.paint("F", level: 5)
        XCTAssertNil(model.electiveToChoose)
        await model.paint("S", level: 6)
        model.dismissNotice()
        XCTAssertNil(model.electiveToChoose)
        XCTAssertEqual(slot?.plannedLevel, 6)
    }
}
