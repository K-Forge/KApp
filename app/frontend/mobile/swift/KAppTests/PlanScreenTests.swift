import XCTest
@testable import KApp

/// What the Planear screen draws and says, apart from how it looks.
final class PlanScreenTests: XCTestCase {
    // The student is in progress at level 3; level 2 is behind.
    private let pensum = fixturePensum(
        fixtureCourse("p", 1), fixtureCourse("now", 3), fixtureCourse("a", 4, requires: ["now"]),
        fixtureCourse("b", 5, requires: ["a"]), fixtureCourse("c", 6, requires: ["b"]), levels: 6
    )
    private let student = fixtureSemaphore(
        fixtureEntry("p", "PASSED", period: "20251"), fixtureEntry("now", "IN_PROGRESS", period: "20252")
    )

    private func data(_ moves: (String, Int)...) -> SemaphoreData {
        let plan = AcademicPlan(
            id: "1", name: "Plan", pensumCode: "T", primary: true,
            placements: moves.map { Placement(pensumItemCode: $0.0, plannedLevel: $0.1, electiveSinuCode: nil, electiveOffered: nil) }
        )
        return SemaphoreData(semaphore: student, pensum: pensum, eligible: ["a"], plan: plan)
    }

    func testThePaletteStartsAtTheNextSemesterAndOffersOneBeyondTheFurthest() {
        let palette = data().palette
        XCTAssertEqual(palette.map(\.level), [4, 5, 6, 7])
        XCTAssertEqual(palette.map(\.semester), [3, 4, 5, 6])
    }

    func testThePaletteCreditsFollowThePlan() {
        XCTAssertEqual(data().palette.first { $0.level == 5 }?.credits, 3)
        let moved = data(("b", 4))
        XCTAssertEqual(moved.palette.first { $0.level == 5 }?.credits, 0)
        XCTAssertEqual(moved.palette.first { $0.level == 4 }?.credits, 6)
    }

    func testAPlanThatGoesPastTheEndAddsOneMoreSemesterButNeverPastTwelve() {
        XCTAssertEqual(data(("c", 9)).palette.last?.level, 10)
        XCTAssertEqual(data(("c", 12)).palette.last?.level, 12)
    }

    func testTheDataCarriesTheWarningsOfItsPlan() {
        XCTAssertTrue(data().warnings.isEmpty)
        XCTAssertEqual(data(("b", 4)).warnings, [CanvasLink(from: "a", to: "b")])
    }

    func testTheListMarksBothRowsOfALineOutOfOrderAndAdmitsNothingElse() {
        let moved = data(("b", 4))
        XCTAssertEqual(SemaphoreStyle.orderWarnings("b", in: moved).count, 1)
        XCTAssertTrue(SemaphoreStyle.orderWarnings("b", in: moved)[0].contains("«Course a»"))
        XCTAssertTrue(SemaphoreStyle.orderWarnings("a", in: moved)[0].contains("«Course b»"))
        XCTAssertTrue(SemaphoreStyle.orderWarnings("c", in: moved).isEmpty)
        XCTAssertTrue(SemaphoreStyle.orderWarnings("b", in: data()).isEmpty)
    }

    func testOnlyTheCanvasSaysTheLineTurnedRed() {
        let item = data().item("a")!
        let notice = PlanNotice.order(.goesFirst(item))
        XCTAssertTrue(notice.text(canvas: true).contains("línea quedó en rojo"))
        XCTAssertFalse(notice.text(canvas: false).contains("línea"))
        XCTAssertTrue(notice.text(canvas: false).contains("triángulo"))
    }

    func testThePanelSaysAnOrderWarningInTwoShortLines() {
        let item = data().item("a")!
        for notice in [PlanNotice.order(.goesFirst(item)), .order(.tooEarly(dependent: item))] {
            XCTAssertLessThan(notice.panelText(canvas: true).count, 80, notice.panelText(canvas: true))
            XCTAssertTrue(notice.panelText(canvas: true).hasSuffix("La línea quedó en rojo."))
            XCTAssertFalse(notice.panelText(canvas: false).contains("línea"))
        }
        XCTAssertEqual(PlanNotice.order(.goesFirst(item)).panelText(canvas: true), "«Course a» la exige antes. La línea quedó en rojo.")
        XCTAssertEqual(PlanNotice.placed(name: "X", semester: "IX").panelText(canvas: true), "«X» quedó en el semestre IX.")
    }

    func testOnlyAWriteThatDidNotGoThroughIsAFailure() {
        XCTAssertTrue(PlanNotice.notSaved(.offline).isFailure)
        XCTAssertTrue(PlanNotice.plansUnread.isFailure)
        XCTAssertFalse(PlanNotice.refused(.passed).isFailure)
        XCTAssertFalse(PlanNotice.planCreated("x").isFailure)
    }

    func testEveryNoticeSaysWhatHappenedInTuAndNeverShowsACode() {
        let item = data().item("a")!
        let notices: [PlanNotice] = [
            .refused(.passed), .refused(.failed), .order(.goesFirst(item)), .order(.tooEarly(dependent: item)),
            .planCreated("Mi plan"), .plansUnread, .placed(name: "X", semester: "IX"), .same(name: "X"),
            .undone(name: "X", semester: "IX"), .undone(name: "X", semester: nil), .notSaved(.refused), .notSaved(.offline), .notSaved(.failed),
        ]
        for notice in notices {
            XCTAssertFalse(notice.text.isEmpty)
            XCTAssertFalse(notice.text.contains("pensumItemCode"))
            XCTAssertFalse(notice.text.lowercased().contains(" usted"))
        }
        XCTAssertTrue(PlanNotice.order(.goesFirst(item)).text.contains("Course a"))
        XCTAssertEqual(PlanNotice.notSaved(.offline).text, "Sin conexión: el cambio no se guardó.")
        XCTAssertNotEqual(PlanNotice.refused(.failed).text, PlanNotice.refused(.passed).text)
    }
}
