import Foundation
import Observation

/// What Inicio read: the week of today, and the week after it when this one has nothing left to
/// show for tomorrow.
struct HomeWeeks: Equatable {
    let today: WeekAgenda
    let following: WeekAgenda?
    /// The next week was needed and could not be read. Then "nothing coming up" is not known, and
    /// Inicio must not say it.
    let followingFailed: Bool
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

    init(service: ScheduleService, calendar: ScheduleCalendar = ScheduleCalendar()) {
        self.service = service
        self.calendar = calendar
    }

    /// Reads today's week, and the next one when nothing is left in this one after today. Called on
    /// the first appearance, on a pull to refresh and when the day changes.
    func load(now: Date = Date()) async {
        let today = calendar.calendar.startOfDay(for: now)
        do {
            let current = try await service.week(containing: calendar.text(today))
            var following: WeekAgenda?
            var followingFailed = false
            let draft = HomeWeeks(today: current, following: nil, followingFailed: false, readAt: now)
            if draft.upcoming(after: today, calendar: calendar) == nil {
                let nextMonday = calendar.adding(weeks: 1, to: calendar.startOfWeek(today))
                do {
                    following = try await service.week(containing: calendar.text(nextMonday))
                } catch APIError.notFound {
                    // No timetable: nothing is coming up, and that is known.
                } catch {
                    followingFailed = true
                }
            }
            // Leaving the tab cancels this task. A cancelled read is not a failed one: change nothing.
            if Task.isCancelled { return }
            weeks = .loaded(HomeWeeks(today: current, following: following, followingFailed: followingFailed, readAt: now))
            isStale = false
        } catch APIError.notFound {
            if Task.isCancelled { return }
            weeks = .none
            isStale = false
        } catch {
            // APIClient reports a cancelled request as `offline`, so the task is what says it.
            if Task.isCancelled || error is CancellationError { return }
            if case .loaded = weeks {
                isStale = true
            } else {
                weeks = .failed(error as? APIError ?? .unreadableResponse)
            }
        }
    }
}
