import XCTest
@testable import KApp

@MainActor
final class CampusEventsTests: XCTestCase {
    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private struct Source: CampusEventsSource {
        let all: [CampusEvent]
        func events() async throws -> [CampusEvent] { all }
    }

    private func model(_ source: CampusEventsSource?, defaults: UserDefaults? = nil) -> EventsModel {
        let store = defaults ?? UserDefaults(suiteName: "events-\(UUID().uuidString)")!
        return EventsModel(source: source, account: "a", defaults: store, calendar: calendar)
    }

    private func event(_ id: String, _ starts: Date, _ ends: Date) -> CampusEvent {
        CampusEvent(id: id, title: id, starts: starts, ends: ends, place: "Plazoleta")
    }

    func testWithoutASourceThereAreNoEvents() async {
        let model = model(nil)
        await model.load()
        XCTAssertFalse(model.isConnected)
        XCTAssertTrue(model.events.isEmpty)
    }

    func testAnEventIsLiveFromItsStartUntilItsEnd() async {
        let model = model(Source(all: [event("later", date(24, 12), date(24, 14)), event("fair", date(21, 15), date(21, 19))]))
        await model.load()
        XCTAssertEqual(model.live(at: date(21, 15)).map(\.id), ["fair"])
        XCTAssertTrue(model.live(at: date(21, 19)).isEmpty)
        XCTAssertEqual(model.upcoming(after: date(21, 16)).map(\.id), ["later"])
        XCTAssertEqual(model.today(at: date(21, 16)), [NowEvent(name: "fair", startMinute: 900, endMinute: 1140, place: "Plazoleta")])
    }

    func testWhatWentToTheCalendarIsRemembered() {
        let store = UserDefaults(suiteName: "events-\(UUID().uuidString)")!
        model(nil, defaults: store).markAdded("fair")
        XCTAssertEqual(model(nil, defaults: store).added, ["fair"])
    }

    func testAnEventSaysWhichClassesItMeets() {
        let lesson = ScheduleFixtures.occurrence(room: "405", start: "16:00", end: "18:00", course: "REDES")
        let fair = NowEvent(name: "Feria", startMinute: 900, endMinute: 1140, place: nil)
        XCTAssertEqual(EventOverlap.clashes(fair, with: [lesson]).map { [$0.start, $0.end] }, [[960, 1080]])
        let later = NowEvent(name: "Charla", startMinute: 1200, endMinute: 1260, place: nil)
        XCTAssertEqual(EventOverlap.text(later, with: [lesson]), "Charla no se cruza con tus clases.")
    }

    func testTheClassRulesThePulseAndTheEventIsASignalBesideIt() {
        let lesson = ScheduleFixtures.occurrence(room: "405", start: "18:15", end: "20:30", course: "REDES")
        let soon = NowState.startingSoon(lesson, startsIn: 25, leaveIn: 21, walkMinutes: 4, progress: 0.2, event: nil)
        XCTAssertEqual(PulseKind.of(soon, live: false), .leave)
        XCTAssertEqual(PulseKind.of(soon, live: true), .both)
        XCTAssertEqual(PulseKind.of(.unknown, live: true), .live)
        XCTAssertEqual(PulseKind.of(.unknown, live: false), .rest)
        XCTAssertEqual(PulseKind.of(.inClass(lesson, minutesLeft: 10, progress: 0.9, event: nil, next: nil), live: true), .rest)
    }
}
