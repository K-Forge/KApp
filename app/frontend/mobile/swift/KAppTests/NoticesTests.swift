import XCTest
@testable import KApp

@MainActor
final class NoticesTests: XCTestCase {
    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)
    private var now: Date { date(21, 10) }

    private func date(_ day: Int, _ hour: Int = 0) -> Date {
        calendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour))!
    }

    private struct Source: NoticesSource {
        let all: [Notice]
        func notices() async throws -> [Notice] { all }
    }

    private func notice(_ id: String, deadline: Date? = nil, title: String = "Aviso") -> Notice {
        Notice(id: id, title: title, text: "Texto", publisher: "U", published: date(20), deadline: deadline)
    }

    private func model(_ all: [Notice], defaults: UserDefaults? = nil) async -> NoticesModel {
        let store = defaults ?? UserDefaults(suiteName: "notices-\(UUID().uuidString)")!
        let model = NoticesModel(source: Source(all: all), account: "a", defaults: store, calendar: calendar)
        await model.load()
        return model
    }

    func testEachNoticeFallsInItsPart() async {
        let model = await model([
            notice("today", deadline: date(21)), notice("week", deadline: date(28)), notice("later", deadline: date(29)),
            notice("open"), notice("gone", deadline: date(20)),
        ])
        let sections = model.sections(at: now)
        XCTAssertEqual(sections.dueSoon.map(\.id), ["today", "week"])
        XCTAssertEqual(Set(sections.recent.map(\.id)), ["later", "open"])
        XCTAssertEqual(sections.past.map(\.id), ["gone"])
        XCTAssertEqual(model.unread(at: now), 4, "a past notice is not counted")
    }

    func testOnlyMarkingMakesANoticeReadAndItIsRemembered() async {
        let store = UserDefaults(suiteName: "notices-\(UUID().uuidString)")!
        let first = await model([notice("open")], defaults: store)
        XCTAssertEqual(first.unread(at: now), 1)
        first.setRead("open", true)
        let again = await model([notice("open")], defaults: store)
        XCTAssertEqual(again.unread(at: now), 0)
        again.setRead("open", false)
        XCTAssertEqual(again.unread(at: now), 1)
    }

    func testTheSearchIgnoresAccentsAndFindsPastNotices() async {
        let model = await model([notice("gone", deadline: date(1), title: "Inscripción"), notice("open")])
        let sections = model.sections(at: now, query: "inscripcion")
        XCTAssertEqual(sections.past.map(\.id), ["gone"])
        XCTAssertTrue(sections.recent.isEmpty)
    }
}
