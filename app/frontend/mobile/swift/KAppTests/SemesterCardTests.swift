import XCTest
@testable import KApp

@MainActor
final class SemesterCardTests: XCTestCase {

    private func summary(
        passed: Int = 60, inProgress: Int = 15, remaining: Int = 105, total: Int = 180, percent: Double = 78.9, level: Int = 5
    ) -> ProgressSummary {
        ProgressSummary(
            creditsPassed: passed, creditsInProgress: inProgress, creditsRemaining: remaining,
            totalCredits: total, percentComplete: percent, currentLevel: level
        )
    }

    func testThePercentIsRoundedAndTheBarIsInFractionsOfThePlan() throws {
        let figures = try XCTUnwrap(SemesterFigures(summary()))
        XCTAssertEqual(figures.percent, 79)
        XCTAssertEqual(figures.level, 5)
        XCTAssertEqual(figures.passedFraction, 60.0 / 180, accuracy: 0.0001)
        XCTAssertEqual(figures.inProgressFraction, 15.0 / 180, accuracy: 0.0001)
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
        let figures = try XCTUnwrap(SemesterFigures(summary(passed: 1, inProgress: 0, remaining: 179)))
        XCTAssertEqual(
            figures.accessibilityLabel,
            "Tu semestre: semestre 5, 79 % del plan. 1 crédito aprobado, 0 créditos en curso, 179 créditos por cursar."
        )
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
