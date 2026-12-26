import XCTest
@testable import KApp

@MainActor
final class SemesterCardTests: XCTestCase {

    private func summary(
        passed: Int = 112, inProgress: Int = 8, remaining: Int = 23, total: Int = 143, percent: Double = 78.3, level: Int = 5
    ) -> ProgressSummary {
        ProgressSummary(
            creditsPassed: passed, creditsInProgress: inProgress, creditsRemaining: remaining,
            totalCredits: total, percentComplete: percent, currentLevel: level
        )
    }

    func testThePercentIsRoundedAndTheBarIsInFractionsOfThePlan() throws {
        let figures = try XCTUnwrap(SemesterFigures(summary()))
        XCTAssertEqual(figures.percent, 78)
        XCTAssertEqual(figures.level, 5)
        XCTAssertEqual(figures.passedFraction, 112.0 / 143, accuracy: 0.0001)
        XCTAssertEqual(figures.inProgressFraction, 8.0 / 143, accuracy: 0.0001)
    }

    func testAPlanWithoutCreditsOrALevelSaysNothing() {
        XCTAssertNil(SemesterFigures(summary(total: 0)))
        XCTAssertNil(SemesterFigures(summary(level: 0)))
    }

    func testTheBarNeverOverflowsWhateverTheServerSays() throws {
        let figures = try XCTUnwrap(SemesterFigures(summary(passed: 200, inProgress: 50, total: 180, percent: 140)))
        XCTAssertLessThanOrEqual(figures.passedFraction + figures.inProgressFraction, 1.0001)
        XCTAssertEqual(figures.percent, 100)
    }

    func testVoiceOverReadsTheLevelThePercentAndEachCreditCount() throws {
        let figures = try XCTUnwrap(SemesterFigures(summary(passed: 1, inProgress: 0, remaining: 1)))
        XCTAssertEqual(
            figures.accessibilityLabel,
            "Tu semestre: semestre 5, 78 % del plan. Créditos: 1 aprobado, 0 en curso, 1 restante."
        )
    }

    func testTheCountsUseTheSingularAndAndroidsWords() throws {
        let one = try XCTUnwrap(SemesterFigures(summary(passed: 1, inProgress: 1, remaining: 1)))
        XCTAssertEqual([one.passedText, one.inProgressText, one.remainingText], ["1 aprobado", "1 en curso", "1 restante"])
        let many = try XCTUnwrap(SemesterFigures(summary()))
        XCTAssertEqual([many.passedText, many.inProgressText, many.remainingText], ["112 aprobados", "8 en curso", "23 restantes"])
    }

    // MARK: the model

    func testThereAreNoFiguresUntilTheSummaryIsReadAndNeverAZero() async {
        let stub = StubSemaphore()
        let model = SemesterModel(service: stub)
        XCTAssertNil(model.figures, "nothing read yet")
        await model.load()
        XCTAssertNil(model.figures, "a summary that failed draws no card")
        stub.summary = .success(summary())
        await model.load()
        XCTAssertEqual(model.figures?.level, 5)
    }

    func testAFailedRefreshKeepsWhatWasRead() async {
        let stub = StubSemaphore()
        stub.summary = .success(summary())
        let model = SemesterModel(service: stub)
        await model.load()
        stub.summary = .failure(.offline)
        await model.load()
        XCTAssertEqual(model.figures?.level, 5)
    }
}
