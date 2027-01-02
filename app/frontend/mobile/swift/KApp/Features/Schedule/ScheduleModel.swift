import Foundation
import Observation

/// The four views of Horario (#184), all drawn from one `GET /api/schedule/me/week`, except the
/// month, which counts classes out of the whole timetable.
enum ScheduleViewKind: String, CaseIterable, Identifiable {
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
    /// The view the person chose, kept for the next time the app opens.
    private(set) var view: ScheduleViewKind

    /// Any date inside the week shown; the server snaps it to that week's Monday.
    private(set) var anchor: Date
    /// 0 is Monday. Starts on today.
    private(set) var selectedDay: Int
    /// The first day of the month the Mes view shows. Starts on today's.
    private(set) var month: Date
    /// The calendar's today. It moves with `refreshToday` when the app returns on another day.
    private(set) var today: Date

    private(set) var openClass: ClassOccurrence?
    private(set) var room: RoomState = .noRoom
    /// The map's name of each building a class has resolved, by `buildingCode`. It replaces the
    /// sede, "Sede Principal", wherever that building's classes are drawn.
    private(set) var buildingNames: [String: String] = [:]

    let calendar: ScheduleCalendar
    private let service: ScheduleService
    private let map: MapService
    /// The walks between buildings, for Horario's warning.
    let walks: Walks
    /// The map's names for rooms SINU gives as codes.
    let rooms: RoomNames
    private let clock: () -> Date
    private let defaults: UserDefaults
    static let viewKey = "schedule.view"
    private var weeks: [String: WeekAgenda] = [:]
    /// Where the last good reading is kept for a start without network; nil for a visitor.
    private let copies: OfflineCache.Account?
    /// When the copy on screen was saved; nil when what is drawn came from the server.
    private(set) var weekSavedAt: Date?
    /// A refresh failed and the week drawn is the one read before.
    private(set) var refreshFailed = false
    private(set) var scheduleSavedAt: Date?

    /// From when what the view shows is, if it is a copy.
    var staleSince: Date? { view == .month ? scheduleSavedAt : weekSavedAt }
    private var roomTask: Task<Void, Never>?

    init(
        service: ScheduleService,
        map: MapService,
        walks: Walks? = nil,
        rooms: RoomNames? = nil,
        copies: OfflineCache.Account? = nil,
        today: Date = AppClock.now(),
        calendar: ScheduleCalendar = ScheduleCalendar(),
        defaults: UserDefaults = .standard,
        clock: @escaping () -> Date = { AppClock.now() }
    ) {
        self.clock = clock
        self.copies = copies
        self.service = service
        self.map = map
        self.walks = walks ?? Walks(map: map)
        self.rooms = rooms ?? RoomNames(map: map)
        self.defaults = defaults
        view = defaults.string(forKey: Self.viewKey).flatMap(ScheduleViewKind.init(rawValue:)) ?? .day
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

    /// Forgets what was read and reads it again, the whole timetable too so the month is as fresh
    /// as the week: pull to refresh.
    func reload() async {
        weeks.removeAll()
        async let whole: Void = loadSchedule(again: true)
        async let current: Void = loadWeek(again: true)
        _ = await (whole, current)
    }

    /// `again` reads even when the timetable is already here. If that read fails, what is drawn
    /// stays: a bad connection on a refresh must not wipe the month's marks.
    private func loadSchedule(again: Bool = false) async {
        if case .loaded = schedule, scheduleSavedAt == nil, !again { return }
        let result = await read { try await self.service.mySchedule() }
        if again, case .loaded = schedule, case .failed = result { return }
        (schedule, scheduleSavedAt) = keeping(result, as: "schedule")
    }

    /// Called when the app comes back to the foreground. If the calendar's day is no longer the
    /// one marked as today, the mark moves. What the person is looking at moves with it only when
    /// they had not gone anywhere else: on today's week with today selected, they follow today;
    /// on a week or a day they chose, they stay, and only the mark changes.
    func refreshToday(_ now: Date = AppClock.now()) async {
        let new = calendar.calendar.startOfDay(for: now)
        let old = today
        guard new != old else { return }
        today = new
        let following = calendar.startOfWeek(anchor) == calendar.startOfWeek(old) && selectedDay == calendar.weekdayIndex(old)
        if month == calendar.startOfMonth(old) { month = calendar.startOfMonth(new) }
        guard following else { return }
        anchor = new
        selectedDay = calendar.weekdayIndex(new)
        await loadWeek()
    }

    /// `again` is a refresh: a week already drawn stays while it is read, and when the read fails.
    private func loadWeek(again: Bool = false) async {
        refreshFailed = false
        let keepsShown = if case .loaded = week { again } else { false }
        let asked = calendar.startOfWeek(anchor)
        let key = calendar.text(asked)
        if let kept = weeks[key] {
            week = .loaded(kept)
            weekSavedAt = nil
            return
        }
        if !keepsShown {
            week = .loading
            weekSavedAt = nil
        }
        let result = await read { try await self.service.week(containing: key) }
        // The person may have moved on to another week while this one was coming.
        guard calendar.startOfWeek(anchor) == asked else { return }
        if case .loaded(let agenda) = result { weeks[key] = agenda }
        // A refusal is an answer; anything else that failed leaves what is drawn.
        if keepsShown, case .failed(let error) = result, error != .forbidden {
            // Leaving the tab cancels the read, which says nothing about the network.
            refreshFailed = !Task.isCancelled
            return
        }
        // A week that is over is shown but not kept.
        (week, weekSavedAt) = keeping(result, as: WeekAgenda.copyName(key), saves: asked >= calendar.startOfWeek(today))
    }

    /// Keeps a good answer and gives the kept one when there is no network. A `404` or a `403` is an answer: the
    /// copy goes and is never shown.
    private func keeping<Value: Codable & Equatable>(_ result: Loadable<Value>, as name: String, saves: Bool = true) -> (Loadable<Value>, Date?) {
        switch result {
        case .loaded(let value):
            if saves { copies?.save(value, as: name) }
        case .none, .failed(.forbidden):
            copies?.remove(name)
        case .failed(.offline):
            if let kept = copies?.read(Value.self, from: name) { return (.loaded(kept.value), kept.savedAt) }
        case .failed, .loading:
            break
        }
        return (result, nil)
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
        defaults.set(view.rawValue, forKey: Self.viewKey)
    }

    /// The day selected, as a date.
    var selectedDate: Date { calendar.adding(days: selectedDay, to: weekStart) }

    /// Whether the day on screen is today. Hoy is shown only when it is not.
    var isOnToday: Bool {
        view == .month
            ? month == calendar.startOfMonth(today)
            : calendar.isSameDay(selectedDate, today)
    }

    /// One day to either side, across the week's edge: Sunday swiped left is the next Monday.
    func shiftDay(by step: Int) async {
        await go(to: calendar.adding(days: step, to: selectedDate))
    }

    /// A swipe in the day views. In 2 días the pair is Saturday and Sunday from either of them, so one
    /// day more would show the same pair: forward goes straight to Monday and back to Friday.
    func swipe(by step: Int) async {
        guard view == .twoDays, selectedDay >= 5 else { return await shiftDay(by: step) }
        await go(to: calendar.adding(days: step > 0 ? 7 : 4, to: weekStart))
    }

    /// Which of `days` (weekday indices) have no classes in the week on screen. A week that is not
    /// read yet has none that are known to be empty.
    func emptyDays(among days: [Int]) -> [Int] {
        guard case .loaded = week else { return [] }
        return days.filter { classes(onWeekday: $0).isEmpty }
    }

    /// Any day, keeping the view that is open.
    func go(to date: Date) async {
        let day = calendar.calendar.startOfDay(for: date)
        selectedDay = calendar.weekdayIndex(day)
        month = calendar.startOfMonth(day)
        if calendar.startOfWeek(day) != calendar.startOfWeek(anchor) {
            anchor = day
            await loadWeek()
        } else {
            anchor = day
        }
    }

    /// Hoy: back to today in one tap, whatever is open.
    func goToToday() async { await go(to: today) }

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

    /// The minute of the day when `index` is today, else nil: a class that already started has nothing to warn about.
    /// Today is the day of the same clock that gives the minute, not `today`, which only moves when the app returns.
    func nowMinute(onWeekday index: Int) -> Int? {
        let now = clock()
        guard calendar.isSameDay(calendar.adding(days: index, to: weekStart), now) else { return nil }
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: now)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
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

    /// Asks the map once for its buildings' names, so that a row says the same building as the class's sheet and not
    /// just the sede. A map that does not answer leaves the sede, and is asked again later.
    func nameBuildings(of classes: [ClassOccurrence]) async {
        guard classes.contains(where: { $0.buildingCode.map { buildingNames[$0] == nil } ?? false }),
              let buildings = try? await map.buildings() else { return }
        for building in buildings { buildingNames[building.code] = building.name }
    }

    /// The room line as a row with a place icon says it: without the words the icon already says.
    func shortRoomLine(of occurrence: ClassOccurrence) -> String {
        RoomText.short(room: occurrence.room, name: rooms.name(for: occurrence), place: place(of: occurrence))
    }

    /// The room alone, for a block with a place icon and no room for the building.
    func doorLine(of occurrence: ClassOccurrence) -> String {
        RoomText.short(room: occurrence.room, name: rooms.name(for: occurrence), place: nil)
    }

    /// The room line of a class: the map's name when it has one, SINU's code until then.
    func roomLine(of occurrence: ClassOccurrence, compact: Bool) -> String {
        RoomText.text(room: occurrence.room, name: rooms.name(for: occurrence), place: compact ? nil : place(of: occurrence))
    }
}
