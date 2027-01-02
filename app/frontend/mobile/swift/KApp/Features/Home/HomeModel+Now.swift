import Foundation

extension HomeModel {
    /// What is happening at `now`, from what was read and nothing else.
    func nowState(at now: Date) -> NowState {
        guard case .loaded(let weeks) = weeks else { return NowModel.state(weeks: nil, now: now, calendar: calendar) }
        let todays = weeks.classes(on: now, calendar: calendar) ?? []
        return NowModel.state(weeks: weeks, now: now, calendar: calendar, events: events?(now) ?? []) { target in
            Leave.previousInOtherBuilding(todays, target)
                .flatMap { Leave.key($0, target) }
                .flatMap { walks?.minutes[$0] }
        }
    }

    /// `nowState` in words, with the room's name from the map when it arrived.
    func nowText(at now: Date) -> NowText {
        NowText.make(nowState(at: now), now: now, calendar: calendar) { occurrence in
            RoomText.text(room: occurrence.room, name: rooms?.name(for: occurrence), place: occurrence.buildingCode.flatMap { buildingName?($0) })
        }
    }
}
