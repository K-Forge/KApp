import Foundation
import Observation

/// What Inicio read: the week of today, and the week after it when this one has nothing left to
/// show for tomorrow.
struct HomeWeeks: Equatable {
    let today: WeekAgenda
    let following: WeekAgenda?
    let readAt: Date
}

/// The next day with classes after today, and its classes.
struct UpcomingDay: Equatable {
    let date: Date
    let classes: [ClassOccurrence]
}

extension HomeWeeks {
    /// The classes of `day`, or nil when the week that day falls in was never read. An empty list
    /// means "no classes", which is something known; nil means "not known", and is not the same.
    func classes(on day: Date, calendar: ScheduleCalendar) -> [ClassOccurrence]? {
        let start = calendar.startOfWeek(day)
        guard let agenda = [today, following].compactMap({ $0 }).first(where: { calendar.date($0.weekStart) == start })
        else { return nil }
        return agenda.classes(onWeekday: calendar.weekdayIndex(day))
    }

    /// Whether the week after `day`'s was read, so that "nothing next week" is something known.
    func knowsNextWeek(after day: Date, calendar: ScheduleCalendar) -> Bool {
        classes(on: calendar.adding(weeks: 1, to: day), calendar: calendar) != nil
    }

    /// The first day after `day` with classes, looking as far as the two weeks read.
    func upcoming(after day: Date, calendar: ScheduleCalendar) -> UpcomingDay? {
        for offset in 1...14 {
            let date = calendar.adding(days: offset, to: calendar.calendar.startOfDay(for: day))
            guard let classes = classes(on: date, calendar: calendar) else { continue }
            if !classes.isEmpty { return UpcomingDay(date: date, classes: classes) }
        }
        return nil
    }
}

/// Inicio's reading of the timetable (#315): today and what comes next. Read-only.
@Observable
@MainActor
final class HomeModel {

    private(set) var weeks: Loadable<HomeWeeks> = .loading
    /// A refresh failed and what is drawn is an older reading. Says so, instead of passing it off as current.
    private(set) var isStale = false

    let calendar: ScheduleCalendar
    private let service: ScheduleService

    /// The walks between buildings, for "Sal antes de las…".
    let walks: Walks?
    /// The map's names for rooms SINU gives as codes.
    let rooms: RoomNames?

    /// Where the last good reading is kept for a start without network; nil for a visitor.
    private let copies: OfflineCache.Account?

    /// The map's name for a building, once the campus was read, so the K and the headline can say where.
    @ObservationIgnored var buildingName: ((String) -> String?)?
    /// Today's events, once something reads them.
    @ObservationIgnored var events: ((Date) -> [NowEvent])?

    init(service: ScheduleService, walks: Walks? = nil, rooms: RoomNames? = nil, copies: OfflineCache.Account? = nil, calendar: ScheduleCalendar = ScheduleCalendar()) {
        self.copies = copies
        self.service = service
        self.walks = walks
        self.rooms = rooms
        self.calendar = calendar
    }

    /// Reads today's week, and the next one when nothing is left in this one after today. Called on
    /// the first appearance, on a pull to refresh and when the day changes.
    func load(now: Date = AppClock.now()) async {
        let today = calendar.calendar.startOfDay(for: now)
        do {
            let current = try await service.week(containing: calendar.text(today))
            var following: WeekAgenda?
            let draft = HomeWeeks(today: current, following: nil, readAt: now)
            if draft.upcoming(after: today, calendar: calendar) == nil {
                let nextMonday = calendar.adding(weeks: 1, to: calendar.startOfWeek(today))
                do {
                    following = try await service.week(containing: calendar.text(nextMonday))
                } catch APIError.notFound {
                    // SINU has no timetable: a week with nothing in it, and that is known.
                    let monday = calendar.adding(weeks: 1, to: calendar.startOfWeek(today))
                    following = WeekAgenda(
                        weekStart: calendar.text(monday),
                        weekEnd: calendar.text(calendar.adding(days: 6, to: monday)),
                        days: Dictionary(uniqueKeysWithValues: WeekAgenda.dayKeys.map { ($0, [ClassOccurrence]()) })
                    )
                } catch {
                    // Not read: what comes next is unknown, and Inicio does not say otherwise.
                }
            }
            // Leaving the tab cancels this task. A cancelled read is not a failed one: change nothing.
            if Task.isCancelled { return }
            weeks = .loaded(HomeWeeks(today: current, following: following, readAt: now))
            isStale = false
            // A week that is over is never shown again: its copy goes.
            copies?.remove(prefixed: WeekAgenda.copyPrefix, before: WeekAgenda.copyName(calendar.text(calendar.startOfWeek(today))))
            copies?.save(current, as: WeekAgenda.copyName(current.weekStart))
            if let following { copies?.save(following, as: WeekAgenda.copyName(following.weekStart)) }
        } catch APIError.notFound {
            if Task.isCancelled { return }
            copies?.remove(WeekAgenda.copyName(calendar.text(calendar.startOfWeek(today))))
            weeks = .none
            isStale = false
        } catch {
            // APIClient reports a cancelled request as `offline`, so the task is what says it.
            if Task.isCancelled || error is CancellationError { return }
            if error as? APIError == .forbidden {
                copies?.remove(WeekAgenda.copyName(calendar.text(calendar.startOfWeek(today))))
            }
            if case .loaded = weeks {
                isStale = true
            } else if error as? APIError == .offline, let kept = copy(of: today) {
                weeks = .loaded(kept)
                isStale = true
            } else {
                weeks = .failed(error as? APIError ?? .unreadableResponse)
            }
        }
    }

    /// The kept week of `today`, and the next one if it was kept too.
    private func copy(of today: Date) -> HomeWeeks? {
        let monday = calendar.startOfWeek(today)
        func kept(_ day: Date) -> Cached<WeekAgenda>? {
            copies?.read(WeekAgenda.self, from: WeekAgenda.copyName(calendar.text(day)))
        }
        guard let current = kept(monday) else { return nil }
        return HomeWeeks(today: current.value, following: kept(calendar.adding(weeks: 1, to: monday))?.value, readAt: current.savedAt)
    }
}
