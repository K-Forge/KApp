import SwiftUI

/// The body of Inicio: what is happening now, "Tu día" and "Mañana". `now` comes from a timeline that ticks
/// every minute, so "En 40 minutos" counts down while the screen is open.
struct DayView: View {
    let model: HomeModel
    let now: Date
    /// A class was tapped: its detail opens.
    var onOpenClass: (ClassOccurrence) -> Void = { _ in }
    /// "Cómo llegar" was tapped; nil for a role with no map, which is then not offered.
    var onDirections: ((ClassOccurrence) -> Void)?
    /// "Mañana" was tapped: Horario opens on that day.
    var onOpenDay: (Date) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var typeSize
    private var calendar: ScheduleCalendar { model.calendar }
    private var today: Date { calendar.calendar.startOfDay(for: now) }

    var body: some View {
        Group {
            switch model.weeks {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 168)
                    .kCard(elevated: true)
            case .none:
                NoticeCard(
                    systemImage: "calendar",
                    title: "Todavía no tienes horario",
                    message: "SINU no tiene un horario tuyo para este periodo. Si ya te matriculaste, aparecerá aquí solo."
                )
            case .failed(let error):
                FailureCard(error: error) { Task { await model.load(now: now) } }
            case .loaded(let weeks):
                loaded(weeks)
            }
        }
        // One reading per day, not one per minute: the id changes only when the date does.
        .task(id: calendar.text(today)) { await model.load(now: now) }
    }

    @ViewBuilder
    private func loaded(_ weeks: HomeWeeks) -> some View {
        // The week of today was not read (the app stayed open past midnight into a new week, or the
        // reading is old and the refresh failed): what today holds is not known, so it is not said.
        if let todays = weeks.classes(on: today, calendar: calendar) {
            content(weeks, DayPlan(classes: todays, minute: minuteOfDay), todays)
                .task(id: walkKey(todays)) { await model.walks?.ensure(day: todays) }
                .task(id: RoomNames.askKey(todays)) { await model.rooms?.ensure(day: todays) }
        } else if model.isStale {
            FailureCard(error: .offline) { Task { await model.load(now: now) } }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 168)
                .kCard(elevated: true)
        }
    }

    private func content(_ weeks: HomeWeeks, _ plan: DayPlan, _ todays: [ClassOccurrence]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.isStale {
                InlineMessage(kind: .info, text: "Sin conexión. Esto es lo último que se leyó, \(when(weeks.readAt)).")
                    .padding(.bottom, 12)
            }
            NowBlock(text: model.nowText(at: now), leave: leaveLine(plan.focus, todays), onOpenClass: onOpenClass, onDirections: onDirections ?? { _ in }, offersDirections: onDirections != nil)
            if !plan.items.isEmpty || !plan.untimed.isEmpty {
                Text("Tu día")
                    .font(KType.section)
                    .foregroundStyle(KColor.text)
                    .padding(.top, 26)
                    .padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
                // From this size on a block cannot hold a name: the day is a list again.
                if typeSize >= .xxLarge {
                    VStack(spacing: 0) {
                        ForEach(Array(plan.items.enumerated()), id: \.offset) { _, item in
                            DayRow(item: item, place: place, onOpen: onOpenClass)
                        }
                    }
                } else if !plan.items.isEmpty {
                    TodayStrip(classes: todays.filter(DayPlan.isTimed), minute: minuteOfDay, place: place, onOpen: onOpenClass)
                }
                ForEach(Array(plan.untimed.enumerated()), id: \.offset) { _, occurrence in
                    UntimedRow(occurrence: occurrence, place: place(occurrence), onOpen: onOpenClass)
                }
            }
            // Only what is known: a day with classes, or a next week that was read and is empty.
            // Never "nothing coming up" because a week was not read.
            if weeks.upcoming(after: today, calendar: calendar) != nil || weeks.knowsNextWeek(after: today, calendar: calendar) {
                UpcomingCard(upcoming: weeks.upcoming(after: today, calendar: calendar), today: today, calendar: calendar, onOpen: onOpenDay)
                    .padding(.top, 22)
            }
        }
    }

    /// The pairs of today that need a walk, as one string: the walks are asked again only when it changes.
    private func walkKey(_ todays: [ClassOccurrence]) -> String {
        todays.compactMap { target in
            Leave.previousInOtherBuilding(todays, target).flatMap { Leave.key($0, target) }
        }.joined(separator: ",")
    }

    /// "Sal antes de las…", for the class coming and only when the map gave the walk. It says what the K does not: that
    /// the way inside the building is not counted.
    private func leaveLine(_ focus: DayPlan.Focus, _ todays: [ClassOccurrence]) -> String? {
        guard case .upcoming(let target, _) = focus,
              let previous = Leave.previousInOtherBuilding(todays, target),
              let key = Leave.key(previous, target), let walk = model.walks?.minutes[key],
              case .at? = Leave.advice(previous: previous, target: target, walkMinutes: walk, nowMinute: minuteOfDay)
        else { return nil }
        return Leave.advice(previous: previous, target: target, walkMinutes: walk, nowMinute: minuteOfDay).map(Leave.text)
    }

    private var minuteOfDay: Int {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: now)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private func place(_ occurrence: ClassOccurrence) -> String {
        RoomText.text(room: occurrence.room, name: model.rooms?.name(for: occurrence), place: nil)
    }

    /// "hoy a las 14:05", or "el 21 sep a las 14:05" when the reading is older than today.
    private func when(_ date: Date) -> String {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: date)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        if calendar.isSameDay(date, today) { return "hoy a las \(time)" }
        return "el \(ScheduleText.range(date, date, calendar).components(separatedBy: " –")[0]) a las \(time)"
    }
}

/// A class of today whose hour cannot be read: said as such, without a place in the day.
private struct UntimedRow: View {
    let occurrence: ClassOccurrence
    let place: String
    let onOpen: (ClassOccurrence) -> Void

    var body: some View {
        Button { onOpen(occurrence) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(CourseName.shown(occurrence.courseName)).font(KType.rowTitle).foregroundStyle(KColor.text)
                Text("Hora sin confirmar · \(place)").font(KType.meta).foregroundStyle(KColor.textSoft)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre el detalle de la clase")
    }
}

/// One line of "Tu día": a class, finished ones muted, or the free time between two.
private struct DayRow: View {
    let item: DayPlan.Item
    let place: (ClassOccurrence) -> String
    let onOpen: (ClassOccurrence) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The column of the hours grows with the letter, so "16:00" never breaks in two.
    @ScaledMetric(relativeTo: .headline) private var timeWidth: CGFloat = 50

    var body: some View {
        switch item {
        case .gap(let minutes):
            Text("Hueco de \(Clock.duration(minutes))")
                .font(KType.body)
                .italic()
                .foregroundStyle(KColor.textSoft)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : timeWidth + 12)
        case .lesson(let occurrence, let status):
            // With large text the time does not fit beside the name: it goes above it instead of breaking in two.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                Text(occurrence.startTime)
                    .font(KType.rowTitle)
                    .foregroundStyle(status == .finished ? KColor.textSoft : KColor.text)
                    .lineLimit(1)
                    .frame(width: typeSize.isAccessibilitySize ? nil : timeWidth, alignment: .leading)
                    .fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    Text(CourseName.shown(occurrence.courseName))
                        .font(KType.rowTitle)
                        .foregroundStyle(status == .finished ? KColor.textSoft : KColor.text)
                    Text(detail(occurrence, status))
                        .font(KType.meta)
                        .foregroundStyle(KColor.textSoft)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44, alignment: .top)
            .padding(.vertical, typeSize.isAccessibilitySize ? 10 : 4)
            .contentShape(Rectangle())
            .onTapGesture { onOpen(occurrence) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Abre el detalle de la clase")
        }
    }

    private func detail(_ occurrence: ClassOccurrence, _ status: DayPlan.Status) -> String {
        switch status {
        case .finished: "Terminó a las \(occurrence.endTime)"
        case .current: "Ahora, hasta las \(occurrence.endTime) · \(place(occurrence))"
        case .upcoming: "\(occurrence.startTime) a \(occurrence.endTime) · \(place(occurrence))"
        }
    }
}

/// "Mañana", or the next day with classes: when it starts and how many there are.
private struct UpcomingCard: View {
    let upcoming: UpcomingDay?
    let today: Date
    let calendar: ScheduleCalendar
    let onOpen: (Date) -> Void

    var body: some View {
        Button { if let upcoming { onOpen(upcoming.date) } } label: { card }
            .buttonStyle(.plain)
            .disabled(upcoming == nil)
            .accessibilityHint(upcoming == nil ? "" : "Abre ese día en Horario")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(KType.section)
                .foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
            Text(summary)
                .font(KType.body)
                .foregroundStyle(KColor.textSoft)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(radius: KMetrics.rowRadius)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        guard let upcoming else { return "Próximos días" }
        if calendar.isSameDay(upcoming.date, calendar.adding(days: 1, to: today)) { return "Mañana" }
        return "\(ScheduleText.weekdays[calendar.weekdayIndex(upcoming.date)]) \(calendar.dayOfMonth(upcoming.date))"
    }

    private var summary: String {
        guard let upcoming else { return "No tienes clases esta semana ni la próxima." }
        let first = upcoming.classes.compactMap { Clock.minutes($0.startTime) == nil ? nil : $0.startTime }.min()
        let start = first.map { "Primera clase a las \($0)" } ?? "Con clases"
        let count = upcoming.classes.count
        return count > 1 ? "\(start) · \(count) clases" : start
    }
}
