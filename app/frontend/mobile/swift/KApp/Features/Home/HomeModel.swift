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
    /// Today's classes.
    func classes(on day: Date, calendar: ScheduleCalendar) -> [ClassOccurrence] {
        let start = calendar.startOfWeek(day)
        guard let agenda = [today, following].compactMap({ $0 }).first(where: { calendar.date($0.weekStart) == start })
        else { return [] }
        return agenda.classes(onWeekday: calendar.weekdayIndex(day))
    }

    /// The first day after `day` with classes, looking as far as the two weeks read.
    func upcoming(after day: Date, calendar: ScheduleCalendar) -> UpcomingDay? {
        for offset in 1...14 {
            let date = calendar.adding(days: offset, to: calendar.calendar.startOfDay(for: day))
            let classes = classes(on: date, calendar: calendar)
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
            let draft = HomeWeeks(today: current, following: nil, readAt: now)
            if draft.upcoming(after: today, calendar: calendar) == nil {
                let nextMonday = calendar.adding(weeks: 1, to: calendar.startOfWeek(today))
                following = try? await service.week(containing: calendar.text(nextMonday))
            }
            weeks = .loaded(HomeWeeks(today: current, following: following, readAt: now))
            isStale = false
        } catch APIError.notFound {
            weeks = .none
            isStale = false
        } catch {
            if case .loaded = weeks {
                isStale = true
            } else {
                weeks = .failed(error as? APIError ?? .unreadableResponse)
            }
        }
    }
}
