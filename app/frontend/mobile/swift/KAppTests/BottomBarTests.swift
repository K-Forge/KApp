import UIKit
import XCTest
@testable import KApp

/// When the bar folds, what its capsule offers, and what its icons are.
@MainActor
final class BottomBarTests: XCTestCase {

    // MARK: - Folding

    func testScrollingDownFoldsItAndScrollingBackUpOpensItSooner() {
        var shrink = BarShrink()
        shrink.scrolled(10)
        XCTAssertFalse(shrink.collapsed, "not far enough yet")
        shrink.scrolled(10)
        XCTAssertTrue(shrink.collapsed)
        shrink.scrolled(-5)
        XCTAssertTrue(shrink.collapsed)
        shrink.scrolled(-5)
        XCTAssertFalse(shrink.collapsed, "8 points back are enough")
    }

    func testAJitterFoldsNothing() {
        var shrink = BarShrink()
        for _ in 0..<20 { shrink.scrolled(10); shrink.scrolled(-1) }
        // Every change of direction starts the count again.
        XCTAssertFalse(shrink.collapsed)
    }

    func testTheTopOfTheContentOpensIt() {
        var shrink = BarShrink()
        shrink.scrolled(40)
        XCTAssertTrue(shrink.collapsed)
        shrink.scrolled(0, atTop: true)
        XCTAssertFalse(shrink.collapsed)
    }

    func testWithAssistiveTechnologyItNeverFolds() {
        var shrink = BarShrink()
        shrink.enabled = false
        shrink.scrolled(500)
        XCTAssertFalse(shrink.collapsed)
    }

    func testChangingTabOpensItAndForgetsWhatWasCounted() {
        var shrink = BarShrink()
        shrink.scrolled(40)
        shrink.open()
        XCTAssertFalse(shrink.collapsed)
        shrink.scrolled(10)
        XCTAssertFalse(shrink.collapsed, "the 40 of before do not count")
    }

    // MARK: - Sizing

    func testRoomToSpareSharesTheWidthEvenlyWithTheActiveTabWider() {
        // 365 is the bar of a 393 point phone.
        let sizing = TabSizing.fit(width: 365, tabs: 5) { 68 * $0 }
        XCTAssertEqual(sizing.factor, 1)
        XCTAssertEqual(sizing.active, sizing.slot * 2.3, accuracy: 0.001)
        XCTAssertEqual(sizing.active + sizing.slot * 4 + 12, 365, accuracy: 0.001)
    }

    func testTheInactiveTabsGiveWayBeforeTheNameDoes() {
        let narrow = TabSizing.fit(width: 310, tabs: 5) { 68 * $0 }
        XCTAssertEqual(narrow.factor, 1)
        XCTAssertEqual(narrow.active, 68 + TabSizing.activeExtra, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(narrow.slot, 44)
    }

    func testOnlyWhenTheSlotsAreAtTheirLeastDoesTheNameShrink() {
        let tight = TabSizing.fit(width: 290, tabs: 5) { 68 * $0 }
        XCTAssertLessThan(tight.factor, 1)
        XCTAssertGreaterThanOrEqual(tight.factor, 0.7)
        XCTAssertGreaterThanOrEqual(tight.slot, 44 - 0.001)
        XCTAssertLessThanOrEqual(68 * tight.factor + TabSizing.activeExtra, tight.active + 0.001)
    }

    func testFewerTabsFillTheSameBar() {
        let sizing = TabSizing.fit(width: 365, tabs: 2) { 68 * $0 }
        XCTAssertEqual(sizing.active + sizing.slot + 12, 365, accuracy: 0.001)
    }

    // MARK: - The capsule

    private let calendar = ScheduleCalendar()
    private func weeks(_ classes: [ClassOccurrence], on day: Date) -> Loadable<HomeWeeks> {
        let key = WeekAgenda.dayKeys[calendar.weekdayIndex(day)]
        let agenda = WeekAgenda(weekStart: calendar.text(calendar.startOfWeek(day)), weekEnd: calendar.text(calendar.adding(days: 6, to: calendar.startOfWeek(day))), days: [key: classes])
        return .loaded(HomeWeeks(today: agenda, following: nil, readAt: day))
    }
    private func at(_ hour: Int, _ minute: Int) -> Date {
        calendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: hour, minute: minute))!
    }

    func testTheNextClassIsOfferedWithItsRoom() {
        let next = ScheduleFixtures.occurrence(start: "18:15", end: "20:30", course: "Cálculo")
        let context = BarContext.make(weeks: weeks([next], on: at(17, 50)), calendar: calendar, now: at(17, 50), hasMap: true, rooms: nil)
        XCTAssertEqual(context, .lesson(next, startsIn: 25, place: "Salón 612"))
        XCTAssertEqual(context?.line, "En 25 minutos · Salón 612")
    }

    func testTheTimeGivesWayBeforeTheRoom() {
        let next = ScheduleFixtures.occurrence(start: "18:15", end: "20:30")
        let context = BarContext.make(weeks: weeks([next], on: at(17, 50)), calendar: calendar, now: at(17, 50), hasMap: true, rooms: nil)
        XCTAssertEqual(context?.shortLine, "25 min · Salón 612")
        XCTAssertEqual(BarContext.shortDuration(75), "1 h 15 min")
        XCTAssertEqual(BarContext.shortDuration(120), "2 h")
        // The room is whole in both forms, whatever its name.
        let long = BarContext.lesson(next, startsIn: 25, place: "Auditorio Principal, bloque norte, piso 3")
        XCTAssertTrue(long.shortLine?.hasSuffix("Auditorio Principal, bloque norte, piso 3") == true)
    }

    func testAScreenThatDoesNotScrollIsNeverScrollable() {
        XCTAssertFalse(BarScroll(offset: 0, content: 800, viewport: 800).scrollable)
        XCTAssertTrue(BarScroll(offset: 0, content: 1400, viewport: 800).scrollable)
        XCTAssertTrue(BarScroll(offset: -30, content: 1400, viewport: 800).atTop, "pulled past the top is the top")
        XCTAssertFalse(BarScroll(offset: 120, content: 1400, viewport: 800).atTop)
    }

    func testAClassUnderWayIsAhora() {
        let current = ScheduleFixtures.occurrence(start: "18:15", end: "20:30")
        let context = BarContext.make(weeks: weeks([current], on: at(19, 0)), calendar: calendar, now: at(19, 0), hasMap: true, rooms: nil)
        XCTAssertEqual(context?.line, "Ahora · Salón 612")
    }

    func testWithNoClassLeftItOffersARoom() {
        let over = ScheduleFixtures.occurrence(start: "08:00", end: "10:00")
        XCTAssertEqual(BarContext.make(weeks: weeks([over], on: at(21, 0)), calendar: calendar, now: at(21, 0), hasMap: true, rooms: nil), .findRoom)
        XCTAssertEqual(BarContext.make(weeks: weeks([], on: at(9, 0)), calendar: calendar, now: at(9, 0), hasMap: true, rooms: nil), .findRoom)
    }

    func testWhatWasNotReadNeverNamesAClass() {
        for state in [Loadable<HomeWeeks>.loading, .none, .failed(.offline)] {
            XCTAssertEqual(BarContext.make(weeks: state, calendar: calendar, now: at(9, 0), hasMap: true, rooms: nil), .findRoom)
        }
    }

    func testAReadingOfAnotherDayIsNotToday() {
        let next = ScheduleFixtures.occurrence(start: "18:15", end: "20:30")
        let yesterday = at(9, 0).addingTimeInterval(-86_400)
        let stale = weeks([next], on: yesterday)
        XCTAssertEqual(BarContext.make(weeks: stale, calendar: calendar, now: at(17, 50), hasMap: true, rooms: nil), .findRoom)
    }

    func testARoleWithNoMapGetsNoCapsule() {
        XCTAssertNil(BarContext.make(weeks: .loading, calendar: calendar, now: at(9, 0), hasMap: false, rooms: nil))
    }

    func testVoiceOverReadsTheWholeCapsule() {
        let next = ScheduleFixtures.occurrence(start: "18:15", end: "20:30", course: "Cálculo diferencial")
        let context = BarContext.lesson(next, startsIn: 25, place: "Salón 612")
        XCTAssertEqual(context.spoken, "Cálculo diferencial. En 25 minutos · Salón 612. Cómo llegar")
        XCTAssertEqual(BarContext.findRoom.spoken, "Buscar un salón")
    }

    // MARK: - The icons

    func testEveryTabHasItsIconsAndNoTwoLookAlike() {
        for tab in KAppDestination.allCases {
            for name in [tab.symbol, tab.activeSymbol] {
                let image = tab.hasOwnIcon ? UIImage(named: name) : UIImage(systemName: name)
                XCTAssertNotNil(image, "\(tab) \(name)")
            }
        }
        XCTAssertEqual(Set(KAppDestination.allCases.map(\.symbol)).count, KAppDestination.allCases.count)
    }

    func testTheSemaforoIsATrafficLightNotFourSquares() {
        // SF Symbols has no traffic light: the app draws its own, in an idle and an active form.
        XCTAssertTrue(KAppDestination.semaphore.hasOwnIcon)
        XCTAssertEqual(KAppDestination.allCases.filter(\.hasOwnIcon), [.semaphore])
        XCTAssertNotEqual(UIImage(named: "SemaforoTab")?.pngData(), UIImage(named: "SemaforoTabFill")?.pngData())
    }

    func testTheBarFollowsTheListItIsGivenNotFiveFixedTabs() {
        XCTAssertEqual(KAppDestination.visible(to: .professor).count, 4)
        XCTAssertEqual(KAppDestination.visible(to: .staff).count, 3)
    }

    func testOnlyScreensThatScrollFoldTheBar() {
        XCTAssertEqual(Set(KAppDestination.allCases.filter(\.foldsBar)), [.profile, .home, .schedule])
    }
}
