import Foundation
import Observation

/// The four views of Horario (#184), all drawn from one `GET /api/schedule/me/week`, except the
/// month, which counts classes out of the whole timetable.
enum ScheduleViewKind: CaseIterable, Identifiable {
    case day, twoDays, week, month

    var id: Self { self }

    var title: String {
        switch self {
        case .day: "Día"
        case .twoDays: "2 días"
        case .week: "Semana"
        case .month: "Mes"
        }
    }
}

/// What reading a timetable ended in.
enum Loadable<Value: Equatable>: Equatable {
    case loading
    case loaded(Value)
    /// `404`: SINU has no timetable for this person this period. A state, not an error.
    case none
    case failed(APIError)
}

/// The room of the class whose sheet is open.
enum RoomState: Equatable {
    /// `room` is null: no classroom assigned for this stretch. Nothing to look up.
    case noRoom
    /// `buildingCode` is null: the sede is not mapped to a building yet. The room, no map.
    case notMapped
    case loading
    case ready(SpaceDetail)
    /// The building is on the map and this room is not yet (`404`). Said as such, not as a failure.
    case notOnMap
    /// The map could not be asked: no network, or the server failed.
    case failed
}

/// Horario (#133): the week, read-only, as a day, two days, the week or the month; and the room of
/// a class, from the map. Nothing here builds a timetable or adds or drops a course: that is
/// SINU's, and the contract has no route for it.
@Observable
@MainActor
final class ScheduleModel {

    private(set) var schedule: Loadable<Schedule> = .loading
    private(set) var week: Loadable<WeekAgenda> = .loading
    private(set) var view: ScheduleViewKind = .day

    /// Any date inside the week shown; the server snaps it to that week's Monday.
    private(set) var anchor: Date
    /// 0 is Monday. Starts on today.
    private(set) var selectedDay: Int
    /// The first day of the month the Mes view shows. Starts on today's.
    private(set) var month: Date
    let today: Date

    private(set) var openClass: ClassOccurrence?
    private(set) var room: RoomState = .noRoom
    /// The map's name of each building a class has resolved, by `buildingCode`. It replaces the
    /// sede, "Sede Principal", wherever that building's classes are drawn.
    private(set) var buildingNames: [String: String] = [:]

    let calendar: ScheduleCalendar
    private let service: ScheduleService
    private let map: MapService
    private var weeks: [String: WeekAgenda] = [:]
    private var roomTask: Task<Void, Never>?

    init(
        service: ScheduleService,
        map: MapService,
        today: Date = Date(),
        calendar: ScheduleCalendar = ScheduleCalendar()
    ) {
        self.service = service
        self.map = map
        self.calendar = calendar
        let day = calendar.calendar.startOfDay(for: today)
        self.today = day
        anchor = day
        selectedDay = calendar.weekdayIndex(day)
        month = calendar.startOfMonth(day)
    }

    // MARK: Reading

    /// The first read, or a retry: the whole timetable and the week on screen.
    func load() async {
        async let whole: Void = loadSchedule()
        async let current: Void = loadWeek()
        _ = await (whole, current)
    }

    /// Forgets what was read and reads it again: pull to refresh.
    func reload() async {
        weeks.removeAll()
        await load()
    }

    private func loadSchedule() async {
        if case .loaded = schedule { return }
        schedule = await read { try await self.service.mySchedule() }
    }

    private func loadWeek() async {
        let asked = calendar.startOfWeek(anchor)
        let key = calendar.text(asked)
        if let kept = weeks[key] {
            week = .loaded(kept)
            return
        }
        week = .loading
        let result = await read { try await self.service.week(containing: key) }
        // The person may have moved on to another week while this one was coming.
        guard calendar.startOfWeek(anchor) == asked else { return }
        if case .loaded(let agenda) = result { weeks[key] = agenda }
        week = result
    }

    private func read<Value>(_ call: () async throws -> Value) async -> Loadable<Value> {
        do {
            return .loaded(try await call())
        } catch APIError.notFound {
            return .none
        } catch {
            return .failed(error as? APIError ?? .unreadableResponse)
        }
    }

    // MARK: Moving around

    func show(_ view: ScheduleViewKind) {
        self.view = view
    }

    func select(day: Int) {
        selectedDay = min(max(day, 0), 6)
    }

    func previous() async { await move(by: -1) }
    func next() async { await move(by: 1) }

    /// An arrow: a month in the Mes view, a week in the others.
    private func move(by step: Int) async {
        if view == .month {
            month = calendar.adding(months: step, to: month)
        } else {
            anchor = calendar.adding(weeks: step, to: anchor)
            await loadWeek()
        }
    }

    /// A day tapped in the Mes view: Día, on that day's week.
    func openDay(_ date: Date) async {
        selectedDay = calendar.weekdayIndex(date)
        view = .day
        if calendar.startOfWeek(date) != calendar.startOfWeek(anchor) {
            anchor = date
            await loadWeek()
        } else {
            anchor = date
        }
    }

    /// The classes of the weekday at `index` of the week on screen.
    func classes(onWeekday index: Int) -> [ClassOccurrence] {
        guard case .loaded(let agenda) = week else { return [] }
        return agenda.classes(onWeekday: index)
    }

    /// The Monday of the week on screen.
    var weekStart: Date { calendar.startOfWeek(anchor) }

    /// Classes per day of the month on screen. Until the whole timetable is here, the month is
    /// drawn without its marks.
    var monthMarks: [Date: Int] {
        guard case .loaded(let whole) = schedule else { return [:] }
        return calendar.classesPerDay(whole, in: month)
    }

    // MARK: A class and its room

    /// Opens a class's sheet and, when it has both a room and a mapped building, asks the map for
    /// that room, always with `buildingCode`, since room numbers repeat across buildings.
    func open(_ occurrence: ClassOccurrence) {
        openClass = occurrence
        roomTask?.cancel()
        guard let number = occurrence.room else {
            room = .noRoom
            return
        }
        guard let building = occurrence.buildingCode else {
            room = .notMapped
            return
        }
        room = .loading
        roomTask = Task { [map] in
            let result: RoomState
            do {
                result = .ready(try await map.space(room: number, buildingCode: building))
            } catch APIError.notFound {
                result = .notOnMap
            } catch {
                result = .failed
            }
            guard !Task.isCancelled, openClass == occurrence else { return }
            if case .ready(let space) = result { buildingNames[building] = space.building.name }
            room = result
        }
    }

    func close() {
        roomTask?.cancel()
        openClass = nil
    }

    /// Where a class is, in words: the map's building name once it is known, the sede as SINU
    /// writes it until then.
    func place(of occurrence: ClassOccurrence) -> String {
        occurrence.buildingCode.flatMap { buildingNames[$0] } ?? occurrence.sede
    }
}
