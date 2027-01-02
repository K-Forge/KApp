import XCTest
@testable import KApp

/// The words of the K's seven states (#496): only what the model knows, 24-hour, no invented events.
final class NowTextTests: XCTestCase {
    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)
    private let now = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!).calendar.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: 10, minute: 0))!
    private let networks = ScheduleFixtures.occurrence(start: "14:00", end: "16:00", course: "Redes II")
    private let databases = ScheduleFixtures.occurrence(start: "08:00", end: "10:00", course: "Bases de Datos")

    private func text(_ state: NowState) -> NowText {
        NowText.make(state, now: now, calendar: calendar) { "Salón \($0.room ?? "?")" }
    }

    func testInAClassItSaysHowLongIsLeftAndWhenItEnds() {
        let t = text(.inClass(databases, minutesLeft: 40, progress: 0.7, event: nil, next: networks))
        XCTAssertEqual(t.headline, "Te quedan 40 minutos")
        XCTAssertEqual(t.short, "Termina 10:00")
        XCTAssertEqual(t.progress, 0.7)
        XCTAssertEqual(t.after, "Después: Redes II\n14:00 · Salón 612")
        XCTAssertEqual(t.target, databases)
    }

    func testBeforeAClassWithTheWalkReadItSaysWhenToLeave() {
        let t = text(.startingSoon(networks, startsIn: 20, leaveIn: 16, walkMinutes: 4, progress: 0.3, event: nil))
        XCTAssertEqual(t.headline, "Sal en 16 minutos")
        XCTAssertEqual(t.short, "Sal en 16 min")
        XCTAssertEqual(t.place, "Salón 612")
        XCTAssertEqual(t.subject, "Redes II")
        XCTAssertEqual(t.time, "14:00")
        XCTAssertEqual(t.walk, "4 min a pie")
    }

    func testLeaveNowAndWithoutTheWalk() {
        XCTAssertEqual(text(.startingSoon(networks, startsIn: 3, leaveIn: 0, walkMinutes: 6, progress: 0.9, event: nil)).headline, "Sal ya")
        let unknownWalk = text(.startingSoon(networks, startsIn: 20, leaveIn: nil, walkMinutes: nil, progress: 0.3, event: nil))
        XCTAssertEqual(unknownWalk.headline, "Empieza en 20 minutos")
        XCTAssertEqual(unknownWalk.short, "En 20 min")
        XCTAssertNil(unknownWalk.walk, "no walk is said when none was read")
    }

    func testAnEventKeepsTheNextClassInView() {
        let fair = NowEvent(name: "Feria de clubes", startMinute: 780, endMinute: 930, place: "Edificio Central")
        let t = text(.inEvent(fair, minutesLeft: 100, progress: 0.2, next: networks))
        XCTAssertEqual(t.headline, "Feria de clubes")
        XCTAssertEqual(t.subject, "Desde las 13:00")
        XCTAssertNil(t.progress, "an event does not end on the dot")
        XCTAssertNotNil(t.after)
    }

    func testFreeTimeSaysUntilWhenAndWhatComesAfter() {
        let t = text(.free(next: networks, freeMinutes: 240))
        XCTAssertEqual(t.headline, "Libre hasta las 14:00")
        XCTAssertEqual(t.short, "Libre 4 h")
        XCTAssertEqual(t.subject, "Después: Redes II")
        XCTAssertNil(t.progress)
    }

    func testTheDayDoneNamesTomorrowOnlyWhenItIsKnown() {
        let tomorrow = UpcomingDay(date: calendar.adding(days: 1, to: calendar.calendar.startOfDay(for: now)), classes: [databases])
        XCTAssertEqual(text(.doneForToday(next: tomorrow)).subject, "Mañana · 08:00\nBases de Datos")
        XCTAssertNil(text(.doneForToday(next: nil)).subject)
        let later = UpcomingDay(date: calendar.adding(days: 3, to: calendar.calendar.startOfDay(for: now)), classes: [databases])
        XCTAssertEqual(text(.noClassesToday(next: later)).subject, "Jueves 24 · 08:00\nBases de Datos")
        XCTAssertEqual(text(.noClassesToday(next: nil)).headline, "Hoy no tienes clases")
    }

    func testWhatIsNotKnownIsSaidAsNotKnown() {
        let t = text(.unknown)
        XCTAssertEqual(t.headline, NowText.unknownHeadline)
        XCTAssertNil(t.target)
        XCTAssertNil(t.progress)
    }

    func testOneMinuteAndOneHourAreSaidInTheSingular() {
        func headline(_ left: Int) -> String {
            text(.inClass(databases, minutesLeft: left, progress: 0.5, event: nil, next: nil)).headline
        }
        XCTAssertEqual(headline(1), "Te queda 1 minuto")
        XCTAssertEqual(headline(60), "Te queda 1 hora")
        XCTAssertEqual(headline(61), "Te quedan 1 hora y 1 minuto")
        XCTAssertEqual(headline(2), "Te quedan 2 minutos")
    }

    func testOnlyAStateWithAnEventSaysItHasOne() {
        let fair = NowEvent(name: "Feria", startMinute: 600, endMinute: 700, place: "Plazoleta")
        XCTAssertTrue(text(.inEvent(fair, minutesLeft: 10, progress: 0.5, next: nil)).hasEvent)
        XCTAssertTrue(text(.inClass(databases, minutesLeft: 10, progress: 0.5, event: fair, next: nil)).hasEvent)
        XCTAssertFalse(text(.inClass(databases, minutesLeft: 10, progress: 0.5, event: nil, next: nil)).hasEvent)
        XCTAssertFalse(text(.unknown).hasEvent)
    }
}
