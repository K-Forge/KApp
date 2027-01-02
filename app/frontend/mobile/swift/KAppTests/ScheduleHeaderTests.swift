import XCTest
@testable import KApp

/// Horario's header: what its large line and the line under it say, and the bars of the week.
@MainActor
final class ScheduleHeaderTests: XCTestCase {

    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func model(view: ScheduleViewKind) async -> ScheduleModel {
        let now = calendar.date("2026-09-21")!.addingTimeInterval(9 * 3600)
        let stub = StubSchedule()
        stub.weeks["2026-09-21"] = .success(ScheduleFixtures.week(start: "2026-09-21", end: "2026-09-27", monday: [
            ScheduleFixtures.occurrence(start: "07:00", end: "07:45"),
            ScheduleFixtures.occurrence(start: "18:15", end: "20:30"),
        ]))
        let defaults = UserDefaults(suiteName: "ScheduleHeaderTests.\(UUID().uuidString)")!
        let model = ScheduleModel(service: stub, map: StubMap(), today: now, calendar: calendar, defaults: defaults, clock: { now })
        await model.load()
        model.show(view)
        return model
    }

    func testADaySaysItsNameItsClassesAndWhenItEnds() async {
        let model = await model(view: .day)

        XCTAssertEqual(ScheduleText.headline(model), "Lunes 21")
        XCTAssertEqual(ScheduleText.summary(model), "2 clases · sales 20:30")

        model.select(day: 1)
        XCTAssertEqual(ScheduleText.headline(model), "Martes 22")
        XCTAssertEqual(ScheduleText.summary(model), "Sin clases")
    }

    func testTheOtherViewsSayTheirRange() async {
        let twoDays = await model(view: .twoDays)
        XCTAssertEqual(ScheduleText.headline(twoDays), "21 – 22 sep")
        XCTAssertEqual(ScheduleText.summary(twoDays), "2 clases")

        let week = await model(view: .week)
        XCTAssertEqual(ScheduleText.headline(week), "21 – 27 sep")

        let month = await model(view: .month)
        XCTAssertEqual(ScheduleText.headline(month), "Septiembre 2026")
        XCTAssertNil(ScheduleText.summary(month))
    }

    func testARangeAcrossTwoMonthsNamesBoth() {
        let start = calendar.date("2026-08-31")!
        XCTAssertEqual(ScheduleText.span(start, calendar.adding(days: 6, to: start), calendar), "31 ago – 6 sep")
    }

    func testTwoDaysMarkThePair() {
        XCTAssertEqual(LoadBars.shown(selected: 0, view: .twoDays), [0, 1])
        XCTAssertEqual(LoadBars.shown(selected: 6, view: .twoDays), [5, 6])
        XCTAssertEqual(LoadBars.shown(selected: 3, view: .day), [3])
    }

    func testABarIsSeenOnTheChosenDayAndOnTheDarkCard() {
        // A purple subject on the purple of the chosen day, in both appearances.
        XCTAssertEqual(LoadBars.paint("#522567", selected: true, dark: false), 0xFFFFFF)
        XCTAssertEqual(LoadBars.paint("#522567", selected: true, dark: true), 0xFFFFFF)
        // The other colours stay their own on it.
        XCTAssertEqual(LoadBars.paint("#539392", selected: true, dark: false), 0x539392)
        XCTAssertEqual(LoadBars.paint("#D51A65", selected: true, dark: true), 0xD51A65)
        // Not chosen: the purple is its own in light and lightened on the dark card.
        XCTAssertEqual(LoadBars.paint("#522567", selected: false, dark: false), 0x522567)
        XCTAssertEqual(LoadBars.paint("#522567", selected: false, dark: true), 0xA892B3)
        XCTAssertGreaterThan(LoadBars.contrast(0xA892B3, 0x1F1A26), 4.5)
    }

    func testTheBarsKeepTheirProportionWhenADayDoesNotFit() {
        XCTAssertEqual(LoadBars.heights(blocks: [1, 2], limit: 52), [9, 18])

        let full = LoadBars.heights(blocks: [4, 4, 2], limit: 52)
        XCTAssertEqual(full.reduce(0, +) + LoadBars.gap * 2, 52, accuracy: 0.001)
        XCTAssertEqual(full[0], full[2] * 2, accuracy: 0.001)
        XCTAssertEqual(LoadBars.heights(blocks: [], limit: 52), [])
    }
}
